#!/usr/bin/env python3
"""Host-side shell regression tests; not an OpenWrt runtime test."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile
import unittest


FRR = Path(__file__).resolve().parents[1]


def fake_uci():
    """Model sequential UCI operations, not concurrent standard delta merging."""
    path = Path(os.environ["UCI_STATE"])
    committed = json.loads(path.read_text())
    args = [arg for arg in sys.argv[2:] if arg != "-q"]
    delta = None
    if "-t" in args:
        index = args.index("-t")
        delta = Path(args[index + 1]) / "snmpd"
        del args[index:index + 2]
    command, *args = args
    failure = committed.get("failure")
    if failure and failure["command"] == command:
        if failure.get("after", 0):
            failure["after"] -= 1
        else:
            del committed["failure"]
            path.write_text(json.dumps(committed))
            return 1
        path.write_text(json.dumps(committed))
    state = json.loads(delta.read_text()) if delta and delta.exists() else committed
    sections = state["sections"]
    if command == "show":
        return 0
    if command == "changes":
        print(state.get("pending", ""), end="")
        return 0
    if command == "add":
        name = f"cfg{len(sections)}"
        sections.append({"name": name, "type": args[1]})
        print(name)
    elif command == "commit":
        state.pop("failure", None)
        state["commits"] = committed.get("commits", 0) + 1
        path.write_text(json.dumps(state))
        return 0
    else:
        key, _, value = args[0].partition("=")
        parts = key.split(".")
        name = parts[1]
        if name.startswith("@agentx["):
            index = int(name[len("@agentx["):-1])
            matches = [s for s in sections if s["type"] == "agentx"]
            section = matches[index] if index < len(matches) else None
        else:
            section = next((s for s in sections if s["name"] == name), None)
        if section is None:
            return 1
        if command == "get":
            value = section.get(parts[2]) if len(parts) == 3 else section["type"]
            if value is None:
                return 1
            print(value)
            return 0
        if command != "set":
            raise AssertionError(command)
        section[parts[2]] = value
    (delta or path).write_text(json.dumps(state))
    return 0


class SnmpTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.env = dict(
            os.environ, PATH=f"{self.bin}:{os.environ['PATH']}", TMPDIR=str(self.root)
        )

    def run_shell(self, script):
        return subprocess.run(
            ["sh", "-c", script], env=self.env, text=True, capture_output=True
        )

    def defaults(self, sections, pending="", present=True, failure=None):
        state = self.root / "uci.json"
        state.write_text(json.dumps({
            "sections": sections, "pending": pending, "failure": failure
        }))
        self.env["UCI_STATE"] = str(state)
        uci = self.bin / "uci"
        uci.write_text(
            "#!/bin/sh\nexec "
            + shlex.join([sys.executable, str(Path(__file__).resolve()), "--uci"])
            + ' "$@"\n'
        )
        uci.chmod(0o755)
        config = self.root / "snmpd"
        if present:
            config.touch()
        script = (FRR / "files/frr-snmp.defaults").read_text().replace(
            "/etc/config/snmpd", str(config)
        )
        result = self.run_shell(script)
        return result, json.loads(state.read_text()), script

    def test_create_without_named_section_collision_and_retry_idempotently(self):
        original = {"name": "agentx", "type": "system", "sysName": "router"}
        result, state, script = self.defaults([original])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(state["sections"][0], original)
        self.assertEqual(state["sections"][1]["agentxsocket"], "/var/run/agentx.sock")
        self.assertEqual(
            state["sections"][1]["agentxperms"], "0660 0750 root network"
        )
        self.assertEqual(state["commits"], 1)
        self.assertEqual(self.run_shell(script).returncode, 0)
        self.assertEqual(json.loads((self.root / "uci.json").read_text()), state)

    def test_existing_anonymous_standard_socket_gets_permissions(self):
        section = {
            "name": "cfg123",
            "type": "agentx",
            "agentxsocket": "/var/run/agentx.sock",
        }
        result, state, _ = self.defaults([section])
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(state["sections"]), 1)
        self.assertEqual(state["sections"][0]["agentxsocket"], section["agentxsocket"])
        self.assertEqual(
            state["sections"][0]["agentxperms"], "0660 0750 root network"
        )

    def test_preserve_custom_socket_permissions_and_unspecified_socket(self):
        sections = [
            {"name": "custom", "type": "agentx", "agentxsocket": "/run/custom.sock"},
            {
                "name": "standard",
                "type": "agentx",
                "agentxsocket": "/var/run/agentx.sock",
                "agentxperms": "0600 0700 root root",
            },
            {"name": "implicit", "type": "agentx"},
        ]
        result, state, _ = self.defaults(sections)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(state["sections"], sections)
        self.assertNotIn("commits", state)

    def test_missing_snmpd_retries_without_changes(self):
        result, state, _ = self.defaults([], present=False)
        self.assertEqual(result.returncode, 1)
        self.assertEqual(state["sections"], [])
        self.assertNotIn("commits", state)

    def test_pending_user_changes_are_not_committed(self):
        result, state, _ = self.defaults([], pending="snmpd.general.enabled='0'\n")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(state["sections"], [])
        self.assertNotIn("commits", state)

    def test_failed_uci_mutations_leave_no_pending_edits_and_can_retry(self):
        failures = [
            {"command": "add"},
            {"command": "set"},
            {"command": "set", "after": 1},
            {"command": "commit"},
        ]
        for failure in failures:
            with self.subTest(failure=failure):
                result, state, script = self.defaults([], failure=failure)
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(state["sections"], [])
                self.assertEqual(state["pending"], "")
                self.assertNotIn("commits", state)
                self.assertEqual(list(self.root.glob("frr-snmp.*")), [])
                result = self.run_shell(script)
                self.assertEqual(result.returncode, 0, result.stderr)
                state = json.loads((self.root / "uci.json").read_text())
                self.assertEqual(state["commits"], 1)
                self.assertEqual(
                    state["sections"][0]["agentxperms"], "0660 0750 root network"
                )
                self.assertEqual(list(self.root.glob("frr-snmp.*")), [])

    def test_failed_changes_check_does_not_modify_configuration(self):
        for after in (0, 1):
            with self.subTest(after=after):
                result, state, _ = self.defaults(
                    [], failure={"command": "changes", "after": after}
                )
                self.assertEqual(result.returncode, 1, result.stderr)
                self.assertEqual(state["sections"], [])
                self.assertEqual(state["pending"], "")
                self.assertNotIn("commits", state)
                self.assertEqual(list(self.root.glob("frr-snmp.*")), [])

    def daemon_args(self, enabled, module, options="", daemon="bgpd", global_options=""):
        config = self.root / "config"
        config.mkdir(exist_ok=True)
        (config / "daemons").write_text(
            f"snmp_enable={enabled}\nbgpd_options={shlex.quote(options)}\n"
            f"frr_global_options={shlex.quote(global_options)}\n"
        )
        modules = self.root / "modules"
        modules.mkdir(exist_ok=True)
        if module:
            (modules / "bgpd_snmp.so").touch()
        binary = self.bin / "bgpd"
        binary.write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
        binary.chmod(0o755)
        (self.root / "run").mkdir(exist_ok=True)
        source = (FRR / "files/frrcommon.sh").read_text()
        source = source.replace('C_PATH="/etc/frr"', f'C_PATH="{config}"')
        source = source.replace("/usr/lib/frr/modules/", f"{modules}/")
        script = source + f"""
is_user_root() {{ return 0; }}
daemon_prep() {{ return 0; }}
vtysh_b() {{ return 0; }}
log_success_msg() {{ :; }}
D_PATH={shlex.quote(str(self.bin))}
V_PATH={shlex.quote(str(self.root / "run"))}
daemon_start {shlex.quote(daemon)}
"""
        result = self.run_shell(script)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.splitlines()

    def test_enabled_installed_module_preserves_options(self):
        args = self.daemon_args("yes", True, "-A 127.0.0.1")
        self.assertEqual(args[-4:], ["-A", "127.0.0.1", "-M", "snmp"])

    def test_disabled_module(self):
        self.assertNotIn("snmp", self.daemon_args("no", True))

    def test_removed_module(self):
        self.assertNotIn("snmp", self.daemon_args("yes", False))

    def test_manual_module_is_not_duplicated(self):
        for option in ("-M snmp", "-Msnmp", "-M snmp:test", "-Msnmp:test"):
            for global_option in (False, True):
                with self.subTest(option=option, global_option=global_option):
                    args = self.daemon_args(
                        "yes", True,
                        options="" if global_option else option,
                        global_options=option if global_option else "",
                    )
                    expected = ["-d", "-F", "traditional", *shlex.split(option)]
                    if global_option:
                        expected = ["-d", *shlex.split(option), "-F", "traditional"]
                    self.assertEqual(args, expected)

    def test_module_name_prefix_does_not_suppress_snmp(self):
        for option in ("-M snmp_extra", "-Msnmp_extra"):
            with self.subTest(option=option):
                args = self.daemon_args("yes", True, option)
                self.assertEqual(
                    args, ["-d", "-F", "traditional", *shlex.split(option), "-M", "snmp"]
                )

    def test_multi_instance_daemon(self):
        args = self.daemon_args("yes", True, daemon="bgpd-20")
        self.assertEqual(args[-4:], ["-n", "20", "-M", "snmp"])

    def test_snmpd_emits_permissions(self):
        source = (FRR.parent / "net-snmp/files/snmpd.init").read_text()
        function = source.split("snmpd_agentx_add() {", 1)[1].split("\n}", 1)[0]
        output = self.root / "snmpd.conf"
        script = """
config_get() {
    case "$3" in
        agentxsocket) eval "$1=\\$TEST_SOCKET";;
        agentxperms) eval "$1=\\$TEST_PERMS";;
    esac
}
"""
        script += "snmpd_agentx_add() {" + function + "\n}\n"
        script += f"CONFIGFILE={shlex.quote(str(output))}\n"
        script += """
TEST_SOCKET=/var/run/agentx.sock
TEST_PERMS='0660 0750 root network'
agentxperms=unchanged
snmpd_agentx_add test
[ "$agentxperms" = unchanged ]
"""
        result = self.run_shell(script)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            output.read_text(),
            "master agentx\nagentXSocket /var/run/agentx.sock\n"
            "agentXPerms 0660 0750 root network\n",
        )


if __name__ == "__main__":
    if sys.argv[1:2] == ["--uci"]:
        sys.exit(fake_uci())
    unittest.main()
