#!/usr/bin/env python3
"""Runs one scenario: makes its disk images, boots the live ISO, runs inside.sh, reports.

usage: drive.py VMDIR SCENARIO
With FROM_PORTABLE set, the installer runs from a portable drive instead of the Fedora live ISO.
A scenario directory holds: disks (one per line: a size like 40G, or 'tumbleweed' for a copy of
the old openSUSE image; 'usb:' before it makes a USB disk), answers.conf, and optionally setup.sh and verify.sh (run in the VM).
"""
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from vm import LIVES, VARS, Vm  # noqa: E402


def make_disks(vmdir, work, scenario, spec):
    disks = []
    for i, line in enumerate(spec):
        bus = "usb" if line.startswith("usb:") else "virtio"
        line = line.removeprefix("usb:")
        path = f"{work}/{scenario}-disk{i}.qcow2"
        if os.path.exists(path):
            os.remove(path)
        if line == "tumbleweed":
            subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", "-F", "qcow2",
                            "-b", f"{vmdir}/images/tumbleweed.qcow2", path, "40G"], check=True)
        else:
            subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", path, line], check=True)
        disks.append((path, "qcow2", bus))
    return disks


def boot_installed(work, scenario, sdir, disks, secure, out_live=""):
    """Powers off the live VM, boots the new system from the same disks, runs boot.sh in it."""
    print("\n>>> booting the installed system", flush=True)
    live = VMS.pop()
    if os.path.exists(f"{sdir}/sb-boot"):
        secure = enroll_for_secure_boot(work, scenario, out_live)
    live.send("sync; poweroff -f\n")
    live.wait_exit(180)
    live.stop()
    user, password = "tester", "testpass"
    vars_name = scenario + ("-sb" if secure else "")
    if os.path.exists(f"{sdir}/other-pc"):
        # A portable drive: boot it alone, on firmware that has never seen it.
        disks = [d for d in disks if d[2] == "usb"]
        vars_name = scenario + "-other"
        subprocess.run(["cp", VARS, f"{work}/{vars_name}-vars.fd"], check=True)
    vm = Vm(work, scenario + "-boot", disks, secure_boot=secure, live=False, vars_name=vars_name)
    VMS.append(vm)
    vm.login(prompt="login: ", user=user, password=password, timeout=420,
             shell=r"\S+@\S+ \S+ [#$]")
    script = ""
    for part in (f"{sdir}/boot", f"{sdir}/../boot-common.sh"):
        with open(part) as f:
            script += f.read() + "\n"
    status, out = vm.run("echo " + password + " | sudo -S -v 2>/dev/null; sudo bash -s <<'BOOT_EOF'\n" + script + "\nBOOT_EOF", 900)
    ok = status == 0 and "RESULT: PASS" in out
    if ok and os.path.exists(f"{sdir}/boot2"):
        # What was changed on the running system must still boot.
        print("\n>>> restarting it", flush=True)
        vm.send("sudo reboot\n")
        vm.login(prompt="login: ", user=user, password=password, timeout=420, shell=r"\S+@\S+ \S+ [#$]")
        with open(f"{sdir}/boot2") as f:
            script = f.read()
        status, out = vm.run("echo " + password + " | sudo -S -v 2>/dev/null; sudo bash -s <<'BOOT_EOF'\n" + script + "\nBOOT_EOF", 600)
        ok = status == 0 and "RESULT: PASS" in out
    return ok


def enroll_for_secure_boot(work, scenario, out):
    """Makes UEFI variables with Secure Boot on, Microsoft's keys (which shim is signed with)
    and the installed system's own key already in shim's MOK list, so no blue screen is needed.
    The live run's variables are the base, so the installer's boot entry is kept."""
    import base64
    import re
    m = re.search(r"MOKCERT_B64:([A-Za-z0-9+/=]+):END", out)
    if not m:
        raise RuntimeError("the live run did not print the signing certificate")
    cert = f"{work}/{scenario}-mok.pem"
    with open(cert, "wb") as f:
        f.write(base64.b64decode(m.group(1)))
    subprocess.run(["virt-fw-vars", "-i", f"{work}/{scenario}-vars.fd", "-o", f"{work}/{scenario}-sb-vars.fd",
                    "--enroll-redhat", "--sb", "--add-mok", "605dab50-e046-4300-abb6-3dd810dd8b23", cert,
                    "-d", "MokNew", "-d", "MokAuth"], check=True)
    return True


VMS = []
RESULT = {}


def host_overlay(work, scenario):
    """A throw-away copy of the built portable drive, so every scenario starts from the same one."""
    base, path = f"{work}/drive-base.qcow2", f"{work}/{scenario}-host.qcow2"
    subprocess.run(["rm", "-f", path], check=True)
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", "-F", "qcow2", "-b", base, path], check=True)
    return path


def clean_up(work, scenario):
    """Removes this scenario's disks, variables and sockets, and no other scenario's."""
    own = re.compile(re.escape(scenario) + r"(-(disk\d+|look|host)\.qcow2|(-sb|-other)?-vars\.fd|(-boot)?\.sock)")
    for name in os.listdir(work):
        if own.fullmatch(name):
            os.remove(f"{work}/{name}")


def main():
    vmdir, scenario = sys.argv[1], sys.argv[2]
    from_portable = bool(os.environ.get("FROM_PORTABLE"))
    work = f"{vmdir}/work-portable" if from_portable else f"{vmdir}/work"
    sdir = os.path.join(os.path.dirname(os.path.abspath(__file__)), "scenarios", scenario)
    with open(f"{sdir}/disks") as f:
        spec = [l.strip() for l in f if l.strip() and not l.startswith("#")]
    secure = False  # the live ISO's kernel is not signed for Secure Boot; see enroll_for_secure_boot
    disks = make_disks(vmdir, work, scenario, spec)
    if os.environ.get("VM_DISK"):  # look at an existing run's disk (through a throw-away overlay)
        overlay = f"{work}/{scenario}-look.qcow2"
        subprocess.run(["rm", "-f", overlay], check=True)
        subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", "-F", "qcow2", "-b",
                        os.environ["VM_DISK"], overlay], check=True)
        disks = [(overlay, "qcow2", "virtio")]
    system = "fedora"
    if os.path.exists(f"{sdir}/live"):
        with open(f"{sdir}/live") as f:
            system = f.read().strip()
    host = None
    if from_portable and scenario != "portable-base":
        system, host = "portable", host_overlay(work, scenario)
    # A Secure Boot scenario needs the installer to see that the firmware has it.
    vm = Vm(work, scenario, disks, secure_boot=secure, system=system,
            sb_capable=os.path.exists(f"{sdir}/sb-boot"), host=host)
    VMS.append(vm)
    try:
        print("booting the live ISO ...", flush=True)
        vm.login(**LIVES[system]["login"])
        status, _ = vm.run("mkdir -p /payload && mount -L ARCHTEST /payload && cp -a /payload /root/p && "
                           "echo mounted", 60, show=False)
        if status:
            raise RuntimeError("could not mount the payload")
        explore = os.environ.get("VM_CMD")  # run one command instead of the installer, then stop
        status, out = vm.run(explore or f"bash /root/p/inside.sh {scenario} {system}", 5400)
        if explore:
            RESULT["ok"] = True
            sys.exit(0)
        ok = status == 0 and "RESULT: PASS" in out
        if ok and os.path.exists(f"{sdir}/boot"):
            ok = boot_installed(work, scenario, sdir, disks, False, out)
        RESULT["ok"] = ok
        sys.exit(0 if ok else 1)
    except Exception as e:  # noqa: BLE001
        print(f"harness error: {e}", file=sys.stderr)
        sys.exit(2)
    finally:
        for v in VMS:
            v.stop()
        # A passing scenario leaves nothing big behind. A failing one keeps its disks for a look
        # (VM_DISK=...), unless KEEP_DISKS is unset and you run tests/clean.sh.
        if RESULT.get("ok") and scenario == "portable-base":
            os.replace(disks[1][0], f"{work}/drive-base.qcow2")
        if RESULT.get("ok") and not os.environ.get("KEEP_DISKS"):
            clean_up(work, scenario)


main()
