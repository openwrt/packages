#!/bin/sh
# shellcheck disable=SC3043  # 目标 shell 为 BusyBox ash，支持 local
# iStoreOS 24.10 等固件的 uhttpd 没有原始流代理：
# 用 HAProxy 在 80 做路径分流 —— /ui、/version 等给 mihomo，其余继续给 LuCI。
#
# ImmortalWrt / 自编译固件常见 uhttpd 不带原始流代理，需要 HAProxy。
# 系统/其他插件也可能已有 HAProxy 实例：不能覆盖 /etc/haproxy.cfg，也不能停掉别人的实例。
# 这里使用 MTUN-XD 自己的配置 + 自己的 PID + 自己的 init 脚本，
# 只接管 80；外部 HAProxy 继续跑它自己的端口。
set -u

STATE=/etc/mtun-xd.haproxy
UHTTPD_BAK=/etc/mtun-xd.haproxy-uhttpd.bak
CFG=/etc/mtun-xd-haproxy.cfg
PID=/var/run/mtun-xd-haproxy.pid
INIT=/etc/init.d/mtun-xd-haproxy
MARK='# mtun-xd managed HAProxy frontend'

say() { printf '%s\n' "$1"; }
die() { printf '✘ %s\n' "$1" >&2; exit 1; }

uhttpd_listens() {
    local cur snap
    # 当前配置仍包含 80 时以当前为准；已改为 8080 时才回看安装前快照。
    cur=$(uci -q get uhttpd.main.listen_http 2>/dev/null | tr '\n' ' ')
    case " $cur " in
        *":80 "*|*" 80 "*) printf '%s\n' $cur; return ;;
    esac
    # 只取 main 段的 listen_http：快照里可能还有别的 uhttpd 段（例如 nginx helper
    # 留下的 mihomo 写盘段），整份文件扫会把它们的端口并进 main。
    snap=$(awk '
        /^[[:space:]]*config[[:space:]]/ {
            inmain = ($2 == "uhttpd" && ($3 == "'\''main'\''" || $3 == "main"))
        }
        inmain && ($1 == "list" || $1 == "option") && $2 == "listen_http" {
            v = $3
            gsub(/^['\''"]|['\''"]$/, "", v)
            print v
        }
    ' "$UHTTPD_BAK" 2>/dev/null)
    if [ -n "$snap" ]; then
        printf '%s\n' $snap
        return
    fi
    printf '0.0.0.0:80\n[::]:80\n'
}

current_listens() {
    uci -q get uhttpd.main.listen_http 2>/dev/null
}

# 只看当前 uci，不看快照 —— 快照回退会把「当前已经 8080」误判成还在 80。
current_has_http80() {
    local v
    for v in $(current_listens); do
        case "$v" in
            80|*:80) return 0 ;;
        esac
    done
    return 1
}

# 80 上处于 LISTEN 的 socket inode（IPv4、IPv6 都看）。
# /proc/net/tcp 的 local_address 形如 00000000:0050，端口是十六进制 0050；
# 第 4 列 st 为 0A 表示 LISTEN，第 10 列是 inode。
# 列出 80 端口上的 LISTEN socket inode。
# 返回 0 两张表都读到 / 1 连 IPv4 表都读不到 / 2 只有 IPv4（IPv6 侧不可读）。
# 只读到一张表不能算完整的 IPv4+IPv6 检查。
listen_inodes() {
    local o4 o6 n4=0 n6=0
    # -r 只说明能打开，不代表读得完。以 awk 的退出码为准，
    # 并且先攒在变量里 —— 读到一半失败时不能把半截 inode 列表交出去。
    if [ -r /proc/net/tcp ]; then
        if o4=$(awk 'NR > 1 && $4 == "0A" && $2 ~ /:0050$/ { print $10 }' /proc/net/tcp 2>/dev/null); then
            n4=1
        fi
    fi
    if [ -r /proc/net/tcp6 ]; then
        if o6=$(awk 'NR > 1 && $4 == "0A" && $2 ~ /:0050$/ { print $10 }' /proc/net/tcp6 2>/dev/null); then
            n6=1
        fi
    fi
    [ "$n4" = 1 ] || return 1
    [ "$n6" = 1 ] || return 2
    [ -n "$o4" ] && printf '%s\n' "$o4"
    [ -n "$o6" ] && printf '%s\n' "$o6"
    return 0
}

# inode 是否在这个列表里。列表是 listen_inodes 的原始输出（换行分隔），
# 先换成空格再比 —— 直接在两边加空格会让第二个及以后的 inode 永远匹配不上。
inode_hit() {
    local list
    list=$(printf '%s' "$2" | tr '\n' ' ')
    case " $list " in
        *" $1 "*) return 0 ;;
    esac
    return 1
}

# 进程启动时刻（/proc/PID/stat 的 starttime），用来判断两次读之间 PID 有没有被复用。
pid_start() {
    local line
    line=$(sed -n '1p' "/proc/$1/stat" 2>/dev/null) || return 1
    [ -n "$line" ] || return 1
    line=${line##*\) }
    set -- $line
    [ $# -ge 20 ] || return 1
    shift 19
    printf '%s' "$1"
}

# exe 路径是不是 uhttpd 本体。可执行文件被删掉后内核会追加 " (deleted)"，
# 那仍然是同一个二进制，必须认。
exe_is_uhttpd() {
    case "${1% (deleted)}" in
        */uhttpd) return 0 ;;
    esac
    return 1
}

# 这个 pid 是不是 uhttpd 本体。
# exe 读得到就以它为准，命令行说什么都不采信；
# exe 读不到才退回 argv[0]，而且必须确认 cmdline 前后是同一个活进程。
pid_is_uhttpd() {
    local exe a0 s0 s1
    exe=$(readlink "/proc/$1/exe" 2>/dev/null)
    if [ -n "$exe" ]; then
        exe_is_uhttpd "$exe"
        return $?
    fi
    s0=$(pid_start "$1")
    [ -n "$s0" ] || return 1
    a0=$(tr '\0' '\n' < "/proc/$1/cmdline" 2>/dev/null | head -1)
    s1=$(pid_start "$1")
    [ "$s0" = "$s1" ] || return 1
    case "$a0" in
        uhttpd|*/uhttpd) return 0 ;;
    esac
    return 1
}

# 80 的监听者是不是 uhttpd 进程。
# 「端口有人在听」和「uhttpd 的配置里有 80」都只是必要条件：用户自装的 nginx
# 占着 80 时两条同时成立而 uhttpd 根本没起来。只有持有那个监听 socket 的进程
# 才能说明接管，所以按 /proc/net/tcp 的 inode 反查 /proc/*/fd。
uhttpd_owns_80() {
    local inos rc ino d e lnk s0 s1 hit
    inos=$(listen_inodes)
    rc=$?
    if [ "$rc" = 1 ]; then
        printf '（读不到 /proc/net/tcp，无法确认 80 的持有者）\n' >&2
        return 1
    fi
    if [ "$rc" = 2 ]; then
        printf '（/proc/net/tcp6 不可读，IPv6 侧无法确认）\n' >&2
        return 1
    fi
    if [ -z "$inos" ]; then
        printf '（80 上没有任何监听）\n' >&2
        return 1
    fi
    for d in /proc/[0-9]*; do
        [ -d "$d/fd" ] || continue
        # 整个 PID 的扫描用启动时刻夹起来：读 fd 之前记一次，确认身份之后再记一次。
        # 两次不一致说明这个 PID 在扫描期间退出并被复用了，
        # 否则就可能把「旧进程持有的 inode」和「新进程的 uhttpd 身份」拼在一起。
        s0=$(pid_start "${d##*/}")
        [ -n "$s0" ] || continue
        hit=0
        for e in "$d"/fd/*; do
            lnk=$(readlink "$e" 2>/dev/null) || continue
            case "$lnk" in
                socket:\[*\])
                    ino=${lnk#socket:[}
                    ino=${ino%]}
                    ;;
                *) continue ;;
            esac
            if inode_hit "$ino" "$inos"; then
                hit=1
                break
            fi
        done
        [ "$hit" = 1 ] || continue
        pid_is_uhttpd "${d##*/}" || continue
        s1=$(pid_start "${d##*/}")
        [ "$s0" = "$s1" ] || continue
        return 0
    done
    printf '（持有 80 的进程不是 uhttpd）\n' >&2
    return 1
}

# 按原始 listen_http 生成 bind，不因为走了 HAProxy 就擅自监听所有网卡。
listen_binds() {
    local v addr seen='' out=''
    for v in $(uhttpd_listens); do
        case "$v" in
            \[*\]:80) addr=${v%:*} ;;
            *:80) addr=${v%:*} ;;
            80) addr=0.0.0.0 ;;
            *) continue ;;
        esac
        [ -n "$addr" ] || addr=0.0.0.0
        [ "$addr" = '*' ] && addr=0.0.0.0
        case " $seen " in *" $addr "*) continue ;; esac
        seen="$seen $addr"
        out="${out}    bind ${addr}:80
"
    done
    [ -n "$out" ] || out='    bind 0.0.0.0:80
'
    printf '%s' "$out"
}

# 健康检查要打 HAProxy 真正 bind 的地址；只 bind 具体 LAN IP 时不能用 127.0.0.1。
probe_host() {
    local v h
    for v in $(uhttpd_listens); do
        case "$v" in
            \[*\]:80) h=${v%:*}; [ "$h" = '[::]' ] && h='[::1]'; printf '%s' "$h"; return ;;
            *:80) h=${v%:*}; case "$h" in 0.0.0.0|'*') h=127.0.0.1 ;; esac; printf '%s' "$h"; return ;;
            80) printf '127.0.0.1'; return ;;
        esac
    done
    printf '127.0.0.1'
}

restore_uhttpd() {
    # 只还原 listen_http，不整份 cp 快照：避免抹掉用户后来加的别的 uhttpd 选项。
    local v vals='' rc=0
    # 当前已经不在 8080（固件/用户改过端口）就不要按快照硬套；只让调用方清状态。
    uhttpd_has_8080 || return 0
    if [ -f "$UHTTPD_BAK" ]; then
        vals=$(uhttpd_listens)
    fi
    uci -q delete uhttpd.main.listen_http || rc=1
    if [ -n "$vals" ]; then
        for v in $vals; do
            uci add_list uhttpd.main.listen_http="$v" || rc=1
        done
    else
        uci add_list uhttpd.main.listen_http='0.0.0.0:80' || rc=1
        uci add_list uhttpd.main.listen_http='[::]:80' || rc=1
    fi
    uci -q commit uhttpd || rc=1
    return "$rc"
}

# 进程活着且不是僵尸（kill -0 对僵尸也成功）。
pid_alive() {
    local st
    kill -0 "$1" 2>/dev/null || return 1
    st=$(sed -n 's/^[0-9]*[[:space:]]*([^)]*)[[:space:]]*\([^ ]*\).*/\1/p' "/proc/$1/stat" 2>/dev/null)
    [ "$st" = 'Z' ] && return 1
    return 0
}

# 活着、不是僵尸、而且命令行里仍然带着本套件的配置路径。
# ⚠️ 只看 pid_alive 不够：PID 会被复用，原来的 HAProxy 死了、这个号被别的进程
#    占了，kill -0 照样成功。那样 `kill -9` 会打到无关进程上，最后的存活检查
#    也会把复用者当成「我们的实例还在」，把 off 误判成失败。
pid_is_ours() {
    local st cmd
    pid_alive "$1" || return 1
    cmd=$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null)
    case "$cmd" in
        *"$CFG"*) return 0 ;;
    esac
    return 1
}

stop_haproxy() {
    local d p pids='' seen='' cmd='' i=0 alive=''
    # 只收 cmdline 含本配置的进程（防重复 install 留下两个实例）。
    # 不直接信 PID 文件：陈旧 PID 可能已经被别的进程复用。
    for d in /proc/[0-9]*; do
        [ -r "$d/cmdline" ] || continue
        p=${d##*/}
        cmd=$(tr '\0' ' ' < "$d/cmdline" 2>/dev/null)
        case "$cmd" in
            *"$CFG"*) pids="$pids $p" ;;
        esac
    done
    for p in $pids; do
        case " $seen " in *" $p "*) continue ;; esac
        seen="$seen $p"
        [ -r "/proc/$p/cmdline" ] || continue
        cmd=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null)
        case "$cmd" in
            *"$CFG"*) kill "$p" 2>/dev/null || true ;;
            *) continue ;;
        esac
    done
    while [ "$i" -lt 10 ]; do
        i=$((i + 1))
        alive=''
        for p in $seen; do
            pid_is_ours "$p" && alive="$alive $p"
        done
        [ -z "$alive" ] && break
        sleep 1
    done
    for p in $seen; do
        # 只对「确认还是我们那个进程」的 PID 上 -9：PID 被复用时它已经是别人的了。
        pid_is_ours "$p" || continue
        kill -9 "$p" 2>/dev/null || true
    done
    i=0
    while [ "$i" -lt 10 ]; do
        i=$((i + 1))
        alive=''
        for p in $seen; do
            pid_is_ours "$p" && alive="$alive $p"
        done
        [ -z "$alive" ] && break
        sleep 1
    done
    for p in $seen; do
        pid_is_ours "$p" && return 1
    done
    rm -f "$PID"
    return 0
}

rollback() {
    stop_haproxy || { printf '✘ 自有 HAProxy 无法停止，保留状态，不继续回滚\n' >&2; return 1; }
    restore_uhttpd || true
    /etc/init.d/uhttpd restart >/dev/null 2>&1 || true
    # 回滚也必须确认 80 真的有人听；验证失败则保留快照，不能把退路删掉。
    i=0
    while [ "$i" -lt 10 ]; do
        netstat -lnt 2>/dev/null | grep -q ':80 ' && break
        i=$((i + 1))
        sleep 1
    done
    if ! netstat -lnt 2>/dev/null | grep -q ':80 '; then
        printf '✘ 回滚后 80 端口未恢复；保留 %s，修复后再处理\n' "$UHTTPD_BAK" >&2
        return 1
    fi
    rm -f "$CFG" "$INIT" "$PID" "$STATE" "$UHTTPD_BAK"
    [ -L /etc/rc.d/S99mtun-xd-haproxy ] && rm -f /etc/rc.d/S99mtun-xd-haproxy
    return 0
}

status() {
    local code p='' host
    [ -f "$STATE" ] || return 1
    [ -f "$PID" ] || return 1
    p=$(cat "$PID" 2>/dev/null)
    [ -n "$p" ] && kill -0 "$p" 2>/dev/null || return 1
    host=$(probe_host)
    code=$(curl -sS -o /dev/null -w '%{http_code}' -m 3 "http://$host/ui/" 2>/dev/null)
    case "$code" in 2??|3??) ;; *) return 1 ;; esac
    printf 'on\n'
}

install_haproxy() {
    if command -v haproxy >/dev/null 2>&1; then
        return 0
    fi
    if command -v apk >/dev/null 2>&1; then
        apk add haproxy >/dev/null 2>&1 || return 1
    elif command -v opkg >/dev/null 2>&1; then
        opkg update >/dev/null 2>&1 || true
        opkg install haproxy >/dev/null 2>&1 || return 1
    else
        return 1
    fi
    command -v haproxy >/dev/null 2>&1 || return 1
}

# LuCI（uhttpd）后端地址：只取原始 80 监听；IPv6-only 也返回 IPv6 回环/原地址。
luci_addr() {
    local v host='' v6=''
    for v in $(uhttpd_listens); do
        case "$v" in
            \[*\]:80) v6=${v%:*};;
            *:80) host=${v%:*}; break ;;
            80) host=127.0.0.1; break ;;
        esac
    done
    [ -n "$host" ] || host="$v6"
    [ -n "$host" ] || host=127.0.0.1
    case "$host" in
        0.0.0.0|'*') host=127.0.0.1 ;;
        '[::]') host='[::1]' ;;
    esac
    printf '%s:8080' "$host"
}

write_cfg() {
    local tmp binds luci tgt
    tgt=${1:-127.0.0.1:9090}
    case "$tgt" in
        *[!0-9A-Za-z.:\[\]-]*) return 1 ;;
        *:*) ;;
        *) return 1 ;;
    esac
    binds=$(listen_binds)
    luci=$(luci_addr)
    tmp=$(mktemp /tmp/mihomo-haproxy.XXXXXX) || return 1
    cat > "$tmp" <<EOF
$MARK
global
    log stdout format raw local0
    maxconn 2048
    expose-experimental-directives

defaults
    log global
    mode http
    option httplog
    option dontlognull
    option forwardfor
    retries 2
    timeout connect 5s
    timeout client 300s
    timeout server 300s
    timeout tunnel 1h
    timeout http-request 15s

frontend lan_http
$binds
    # 先解码 unreserved，再合并斜杠/剥离点段；顺序反了会让 %2e 绕过入口 ACL。
    http-request normalize-uri percent-decode-unreserved
    http-request normalize-uri path-merge-slashes
    http-request normalize-uri path-strip-dot
    http-request normalize-uri path-strip-dotdot
    acl is_mihomo path_beg /ui /version /logs /traffic /memory /configs /proxies /group /rules /connections /providers /cache /dns /storage /restart /upgrade
    # 配置工具只允许两个入口：面板绿点（/ui/）与 LuCI iframe（/cgi-bin/luci/）。
    # 其他任何直开、跨站 iframe、拼参数/拼 Referer 或直接取资源的请求一律 403。
    # 同源 = Referer 的 scheme://host 严格等于本次请求的 scheme + Host（lower；Host 带端口按带端口比）。
    http-request set-var-fmt(txn.req_origin) http://%[req.hdr(Host),lower] if !{ ssl_fc }
    http-request set-var-fmt(txn.req_origin) https://%[req.hdr(Host),lower] if { ssl_fc }
    http-request set-var(txn.ref_path) req.hdr(Referer),lower,'regsub("^[^:/]+://[^/?#]+","")'
    acl ref_same_origin req.hdr(Referer),lower,'regsub("^([^:/]+://[^/?#]+).*","\1")',strcmp(txn.req_origin) eq 0
    acl ref_path_ui var(txn.ref_path) -m beg /ui/
    acl ref_path_config var(txn.ref_path) -m beg /ui/config/
    acl ref_path_luci var(txn.ref_path) -m beg /cgi-bin/luci/
    acl config_area path_reg ^/ui/config(/|$)
    acl config_doc path /ui/config /ui/config/ /ui/config/index.html
    acl config_panel_asset path /ui/config/theme.js /ui/config/btn.js
    acl config_cross_site hdr(Sec-Fetch-Site) -m str cross-site
    acl config_dest_doc hdr(Sec-Fetch-Dest) -m str document
    acl config_entry_panel urlp(panel_entry) -m str 1
    acl config_entry_luci urlp(noframe) -m str 1
    acl config_cookie req.cook(mtun_xd_config_entry) -m str 1
    # %2f 这类保留字符不会被 normalize-uri 解码；/ui 静态路径不应含百分号，残留一律拒绝。
    acl config_encoded path_reg -i ^/ui(/|$).*%
    http-request deny deny_status 403 if config_encoded
    # 明确跨站的配置工具请求一律 403（面板有 SW 时导航可能不带 Sec-Fetch，故不强制其存在）。
    http-request deny deny_status 403 if config_area config_cross_site
    # 非文档资源（脚本/样式/工具文件）：同源 + 已打开的配置页自引用（/ui/config/），
    # 或同源面板页（以 /ui/ 开头但不是 /ui/config/）正在加载 theme.js / btn.js。
    http-request deny deny_status 403 if config_area !config_doc !ref_same_origin
    http-request deny deny_status 403 if config_area !config_doc !config_panel_asset !ref_path_config
    http-request deny deny_status 403 if config_area !config_doc config_panel_asset !ref_path_ui
    http-request deny deny_status 403 if config_area !config_doc config_panel_asset ref_path_config
    # 文档：同源 + 面板页（/ui/ 且非 /ui/config/）或 LuCI（/cgi-bin/luci/）。
    http-request deny deny_status 403 if config_doc !ref_same_origin
    http-request deny deny_status 403 if config_doc !ref_path_luci !ref_path_ui
    http-request deny deny_status 403 if config_doc !ref_path_luci ref_path_config
    # 面板文档：绿点参数 + 入口 cookie。
    http-request deny deny_status 403 if config_doc ref_path_ui !ref_path_config !config_entry_panel
    http-request deny deny_status 403 if config_doc ref_path_ui !ref_path_config !config_cookie
    # LuCI 文档：一律 noframe=1（含探活请求）；顶层直链 document 拒绝。
    http-request deny deny_status 403 if config_doc ref_path_luci !config_entry_luci
    http-request deny deny_status 403 if config_doc ref_path_luci config_dest_doc
    use_backend mihomo if is_mihomo
    default_backend luci

backend luci
    server uhttpd $luci check

backend mihomo
    server mihomo $tgt check
EOF
    haproxy -c -f "$tmp" >/dev/null 2>&1 || { rm -f "$tmp"; return 1; }
    mv -f "$tmp" "$CFG" || { rm -f "$tmp"; return 1; }
}

install_init() {
    cat > "$INIT" <<'EOF'
#!/bin/sh /etc/rc.common
START=99
STOP=10
start() {
    [ -f /etc/mtun-xd-haproxy.cfg ] || return 0
    /usr/sbin/haproxy -D -f /etc/mtun-xd-haproxy.cfg -p /var/run/mtun-xd-haproxy.pid
}
stop() {
    [ -f /var/run/mtun-xd-haproxy.pid ] || return 0
    kill "$(cat /var/run/mtun-xd-haproxy.pid)" 2>/dev/null || true
    rm -f /var/run/mtun-xd-haproxy.pid
}
EOF
    chmod 755 "$INIT" || return 1
    "$INIT" enable >/dev/null 2>&1 || return 1
}

move_uhttpd() {
    local old v rc=0
    old=$(uci -q get uhttpd.main.listen_http 2>/dev/null)
    if [ -z "$old" ]; then
        old='0.0.0.0:80 [::]:80'
    fi
    uci -q delete uhttpd.main.listen_http || rc=1
    for v in $old; do
        case "$v" in
            *:80) v="${v%:80}:8080" ;;
            80)   v=8080 ;;
        esac
        uci add_list uhttpd.main.listen_http="$v" || rc=1
    done
    uci commit uhttpd || rc=1
    return "$rc"
}

# 80 端口健康判据：/ 由 uhttpd/LuCI 应答，2xx/3xx 之外，401/403 也说明后端已收到
# 请求（只是要求认证或禁止直开目录），不能据此判定 HAProxy 分流失败；真正的回滚
# 条件是 /ui/ 未返回 2xx 或 /version 未返回 200/401（mihomo 无 secret 时正常 401）。
health_codes_ok() {
    case "$2" in 2??) ;; *) return 1 ;; esac
    case "$3" in 200|401) ;; *) return 1 ;; esac
    case "$1" in 2??|3??|401|403) return 0 ;; esac
    return 1
}

install_all() {
    local ok=0 i root_code ui_code ver_code tgt host
    tgt=${1:-127.0.0.1:9090}

    if [ ! -f "$STATE" ]; then
        # 初始安装：uhttpd 必须在 80，否则不能安全接管。
        [ -f "$UHTTPD_BAK" ] || cp -p /etc/config/uhttpd "$UHTTPD_BAK" || die '备份 uhttpd 失败'
        if ! current_has_http80; then
            die 'uhttpd 未监听 80，拒绝接管（可能是非标准端口配置）'
        fi
        if [ "$(uci -q get uhttpd.main.enabled 2>/dev/null)" = 0 ]; then
            die 'uhttpd 主服务是停用的 —— 不能走 HAProxy 分流（先把 LuCI 恢复）'
        fi
        install_haproxy || die 'HAProxy 安装失败（检查软件源/网络）'
    elif current_has_http80; then
        # 固件升级/手动改回 80 后，旧快照已过期；当前还在 80 时刷新一次。
        cp -p /etc/config/uhttpd "$UHTTPD_BAK" || die '刷新 uhttpd 快照失败'
    elif ! uhttpd_has_8080; then
        die '当前 uhttpd 既不在 80 也不在 8080，拒绝按快照接管'
    fi

    # 先腾 80 再动 uhttpd：失败就停手，不能留下「新配置 + 旧实例」的半截状态。
    stop_haproxy || die '旧 HAProxy 实例无法停止（保留状态，不覆盖）'
    write_cfg "$tgt" || { rollback; die 'HAProxy 配置生成或校验失败'; }
    move_uhttpd || { rollback; die '修改 uhttpd 监听失败'; }
    /etc/init.d/uhttpd restart >/dev/null 2>&1 || { rollback; die 'uhttpd 重启失败'; }
    sleep 1
    printf '%s\n' "$tgt" > "$STATE" || { rollback; die '写 HAProxy 状态失败'; }
    install_init || { rollback; die '安装 HAProxy 启动脚本失败'; }

    "$INIT" enable >/dev/null 2>&1 || true
    "$INIT" start >/dev/null 2>&1 || { rollback; die 'HAProxy 启动失败'; }

    # 快照已存在，这里才能按原始监听推导健康检查地址（具体 LAN IP / IPv6）。
    host=$(probe_host)
    i=0
    while [ "$i" -lt 10 ]; do
        i=$((i + 1))
        root_code=$(curl -sS -o /dev/null -w '%{http_code}' -m 5 "http://$host/" 2>/dev/null)
        ui_code=$(curl -sS -o /dev/null -w '%{http_code}' -m 5 "http://$host/ui/" 2>/dev/null)
        ver_code=$(curl -sS -o /dev/null -w '%{http_code}' -m 5 "http://$host/version" 2>/dev/null)
        if health_codes_ok "$root_code" "$ui_code" "$ver_code"; then
            ok=1; break
        fi
        sleep 1
    done
    [ "$ok" = 1 ] || { rollback; die "80 端口健康检查失败（/=$root_code，/ui/=$ui_code，/version=$ver_code）"; }
    printf 'on\n'
}

uhttpd_has_8080() {
    local v
    for v in $(uci -q get uhttpd.main.listen_http 2>/dev/null); do
        case "$v" in 8080|*:8080) return 0 ;; esac
    done
    return 1
}

off() {
    local i=0 failed=0
    # 返回码契约 —— 调用方必须区分，不能把非 0 一律当成「HAProxy 还在」：
    #   0  已完整退出：80 上确实是 uhttpd（它自己的配置里含 80），自有
    #      cfg/init/PID/快照都已删除
    #   1  uhttpd 配置与快照没被碰过，回滚是安全的。但这**不等于**什么都没发生：
    #      多实例时可能停掉了其中一个、另一个没停掉，所以也不能据此断定
    #      「HAProxy 一定还在」。调用方要恢复旧配置，得自己确认还有可用实例。
    #   2  已进入不可逆阶段：restore_uhttpd 已经跑过 —— 它可能什么都没改
    #      （uhttpd 本来就不在 8080 时第一行就 return 0）、可能改了一半、
    #      也可能只改了 /tmp/.uci 暂存区；实例也已经停了。
    #      现场可能发生部分改变。调用方绝不能把「listen 80 + 反向代理」的旧配置
    #      写回去，那会造出一个等不到 HAProxy 的 80。快照仍在，留给管理员看现场。
    # 没有安装痕迹就不要动 uhttpd：这可能是原生/nginx 路径，只是有人误跑了 off。
    if [ ! -f "$STATE" ] && [ ! -f "$UHTTPD_BAK" ] && [ ! -f "$CFG" ] && [ ! -f "$INIT" ]; then
        printf 'off\n'
        return 0
    fi
    stop_haproxy || { printf '✘ 自有 HAProxy 无法停止，保持原样\n' >&2; return 1; }
    restore_uhttpd || failed=1
    # restart 自己的返回码要单独看：80 上有人监听**不等于** uhttpd 接管了 80，
    # 用户自装的 nginx 占着 80 时 netstat 照样通过。
    /etc/init.d/uhttpd restart >/dev/null 2>&1 || failed=1

    # 还原完确认 80 真的恢复；失败则把我们的实例拉回原样，不能停在半关状态。
    i=0
    while [ "$i" -lt 10 ]; do
        netstat -lnt 2>/dev/null | grep -q ':80 ' && break
        i=$((i + 1))
        sleep 1
    done
    if [ "$failed" = 1 ] || ! netstat -lnt 2>/dev/null | grep -q ':80 '; then
        # 只有在 uhttpd 还被我们留在 8080 时才把 HAProxy 拉回；
        # 否则先把 uhttpd 的 listen 退回安装前，再决定。
        if uhttpd_has_8080; then
            [ -x "$INIT" ] && "$INIT" enable >/dev/null 2>&1 || true
            [ -x "$INIT" ] && "$INIT" start >/dev/null 2>&1 || true
            printf '✘ 80 端口未恢复 —— 已把 MTUN-XD HAProxy 拉回；快照保留在 %s，修复后请重新执行 off\n' "$UHTTPD_BAK" >&2
            # 实例虽然被拉回来了，但 uhttpd 的 listen 已经被 restore_uhttpd 改过，
            # 现场不再是原样 —— 按契约返回 2，别让调用方以为可以照旧回滚。
            return 2
        fi
        # 重试要重新评估 failed，而且 restore 与 restart 两步都要算：
        # 只盯 restart 的返回码，会把「配置文件没恢复、进程恰好起来了」当成成功。
        failed=0
        restore_uhttpd >/dev/null 2>&1 || failed=1
        /etc/init.d/uhttpd restart >/dev/null 2>&1 || failed=1
        i=0
        while [ "$i" -lt 10 ]; do
            netstat -lnt 2>/dev/null | grep -q ':80 ' && break
            i=$((i + 1)); sleep 1
        done
        # restart 自己报了失败就直接收手：这时 80 上有监听，多半是别人的。
        if [ "$failed" = 1 ] || ! netstat -lnt 2>/dev/null | grep -q ':80 '; then
            printf '✘ 80 端口未恢复，uhttpd 也回不到安装前；快照保留在 %s，请先修复 uhttpd 后执行 off\n' "$UHTTPD_BAK" >&2
            # 走到这里：实例已停、uhttpd 退不回安装前 ⇒ 现场已不可逆，返回 2。
            return 2
        fi
    fi
    # 只有确认 80 已由 uhttpd 接管，才允许关闭自启和删文件。
    # ⚠️ 上面两处判断看的是「80 上有人在听」，那不一定是 uhttpd：用户自装的
    #    nginx 之类占着 80 时，uhttpd 其实没起来却照样被判成功，快照一删就再也
    #    回不去了。所以这里再独立查一次 uhttpd 自己的监听配置。
    #    走到这一步说明 restore_uhttpd 的 commit 已经成功（commit 失败会把
    #    failed 置 1，走不到这儿），所以读到的是落盘后的值。
    if ! current_has_http80; then
        printf '✘ 80 端口有监听但不是 uhttpd（它自己的配置里没有 80）—— 保留快照 %s，请检查后重试\n' "$UHTTPD_BAK" >&2
        return 2
    fi
    # 配置里有 80、restart 也报了成功，仍然只说明「应该由 uhttpd 听」。
    # 只有持有 80 那个监听 socket 的进程才说明它真的接管了。
    if ! uhttpd_owns_80; then
        printf '✘ 无法确认 80 已由 uhttpd 接管 —— 保留快照 %s，请检查后重试\n' "$UHTTPD_BAK" >&2
        return 2
    fi
    [ -x "$INIT" ] && "$INIT" disable >/dev/null 2>&1 || true
    rm -f "$STATE" "$CFG" "$INIT" "$PID" "$UHTTPD_BAK"
    [ -L /etc/rc.d/S99mtun-xd-haproxy ] && rm -f /etc/rc.d/S99mtun-xd-haproxy
    printf 'off\n'
}

case "${1:-status}" in
    install|on) install_all "${2:-}" ;;
    off|uninstall) off ;;
    status) status ;;
    *) say '用法: mihomo-haproxy.sh install [ip:port] | off | status'; exit 2 ;;
esac
