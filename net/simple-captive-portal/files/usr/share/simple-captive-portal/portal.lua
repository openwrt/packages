
function get_mac(ip)
    local file = io.open("/proc/net/arp", "r")
    if not file then
        return nil, "Unable to open /proc/net/arp"
    end

    -- Skip header
    file:read("*l")

    for line in file:lines() do
        local entry_ip, hw_type, flags, mac, mask, device =
            line:match("^(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)%s+(%S+)")

        if entry_ip == ip and flags == "0x2" then
            file:close()

            if mac == "00:00:00:00:00:00" then
                return nil, "MAC address not resolved"
            end

            return mac
        end
    end

    file:close()
    return nil, "IP not found in ARP table"
end

function handle_request(env)
    local mac, err = get_mac(env.REMOTE_ADDR)
    if mac == nil then
        uhttpd.send("Status: 500 Internal Server Error\r\n")
        uhttpd.send("Server: simple-captive-portal\r\n")
        uhttpd.send("Content-Type: text/plain\r\n\r\n")
        uhttpd.send("ERROR: MAC not found for IP " .. env.REMOTE_ADDR)
        return
    end

    ret = os.execute("nft add element inet simple-captive-portal guest_macs { " .. tostring(mac) .. " }")
    if ret ~= 0 then
        uhttpd.send("Status: 500 Internal Server Error\r\n")
        uhttpd.send("Server: simple-captive-portal\r\n")
        uhttpd.send("Content-Type: text/plain\r\n\r\n")
        uhttpd.send("ERROR: failed to add mac to set\n")
        return
    end

    uhttpd.send("Status: 200 OK\r\n")
    uhttpd.send("Server: simple-captive-portal\r\n")
    uhttpd.send("Content-Type: text/plain\r\n\r\n")
    uhttpd.send("You now have internet access\n")
end
