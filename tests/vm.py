#!/usr/bin/env python3
"""Boots a live ISO (Fedora, or the one a scenario names) in KVM on image files only, and drives it over the serial console.

usage: vm.py WORKDIR SCENARIO [--keep]
Everything the VM can touch is a file under WORKDIR; no host disk is ever attached.
"""
import glob
import os
import re
import socket
import subprocess
import sys
import time


def firmware(*candidates):
    """The first firmware file that exists: openSUSE keeps them in /usr/share/qemu, Arch (edk2-ovmf)
    and Fedora in /usr/share/edk2."""
    for path in candidates:
        if os.path.exists(path):
            return path
    raise SystemExit("no UEFI firmware found; install edk2-ovmf (Arch) or qemu-ovmf-x86_64 (openSUSE): " + candidates[0])


CODE = firmware("/usr/share/qemu/ovmf-x86_64-4m-code.bin", "/usr/share/edk2/x64/OVMF_CODE.4m.fd",
                "/usr/share/edk2/ovmf/OVMF_CODE.fd")
VARS = firmware("/usr/share/qemu/ovmf-x86_64-4m-vars.bin", "/usr/share/edk2/x64/OVMF_VARS.4m.fd",
                "/usr/share/edk2/ovmf/OVMF_VARS.fd")
# Secure Boot firmware; Arch has no variables file with Microsoft's keys pre-enrolled, which is fine:
# drive.py enrolls them with virt-fw-vars.
MS_CODE = firmware("/usr/share/qemu/ovmf-x86_64-ms-4m-code.bin", "/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd",
                   "/usr/share/edk2/ovmf/OVMF_CODE.secboot.fd")
MS_VARS = firmware("/usr/share/qemu/ovmf-x86_64-ms-4m-vars.bin", "/usr/share/edk2/x64/OVMF_VARS.4m.fd",
                   "/usr/share/edk2/ovmf/OVMF_VARS.fd")
ANSI = re.compile(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b[\]P][^\x07\x1b]*(\x07|\x1b\\)?|\x1b.")


# The live systems a scenario can boot (its "live" file; Fedora without one). Kernel and initrd are
# taken out of the ISO so that the console can be put on the serial line. The others are attached
# as USB disks, as a real stick is, so the installer has to leave that disk alone.
LIVES = {
    "fedora": {"iso": "Fedora-Workstation-Live-45-1.4.x86_64.iso", "usb": False,
               "kernel": "boot/x86_64/loader/linux", "initrd": "boot/x86_64/loader/initrd",
               "append": "root=live:CDLABEL=Fedora-WS-Live-45 rd.live.image console=ttyS0 "
                         "systemd.unit=multi-user.target rd.plymouth=0 plymouth.enable=0",
               "login": {"prompt": "localhost-live login: "}},
    "arch": {"iso": "archlinux-x86_64.iso", "usb": True,
             "kernel": "arch/boot/x86_64/vmlinuz-linux", "initrd": "arch/boot/x86_64/initramfs-linux.img",
             "append": "archisobasedir=arch archisolabel={label} console=ttyS0",
             "login": {"prompt": "archiso login: "}},
    "debian": {"iso": "debian-live-standard.iso", "usb": True,
               "kernel": "live/vmlinuz*", "initrd": "live/initrd.img*",
               "append": "boot=live components console=ttyS0",
               "login": {"prompt": "debian login: ", "user": "user", "password": "live", "become": "sudo -i"},
               "ram": 4096},
    # Not an ISO: a portable drive made by the installer itself (the portable-base scenario),
    # booted from USB. tester is let through sudo on it, for these tests only.
    "portable": {"login": {"prompt": "portahost login: ", "user": "tester", "password": "testpass",
                           "shell": r"\S+@\S+ \S+ [#$]", "become": "sudo -i", "timeout": 420}},
}


def live_files(work, name):
    """Takes the kernel and initrd of a live ISO out of it, once; returns (iso, kernel, initrd, label)."""
    live = LIVES[name]
    iso = f"{work}/../images/{live['iso']}"
    if not os.path.exists(iso):
        raise SystemExit(f"missing {iso}")
    out = f"{work}/boot-{name}"
    patterns = [live["kernel"], live["initrd"]]
    if not all(glob.glob(f"{out}/{p}") for p in patterns):
        subprocess.run(["7z", "x", "-y", f"-o{out}", iso, *patterns], check=True, stdout=subprocess.DEVNULL)
    kernel, initrd = (sorted(glob.glob(f"{out}/{p}"))[0] for p in patterns)
    label = subprocess.run(["blkid", "-p", "-s", "LABEL", "-o", "value", iso],
                           capture_output=True, text=True, check=True).stdout.strip()
    return iso, kernel, initrd, label


class Vm:
    def __init__(self, work, name, disks, secure_boot=False, ram=6144, live=True, vars_name=None, system="fedora",
                 sb_capable=False, host=None):
        ram = LIVES[system].get("ram", ram) if live else ram
        self.work, self.name = work, name
        self.sock_path = f"{work}/{name}.sock"
        self.log = open(f"{work}/{name}.log", "w")
        vars_file = f"{work}/{vars_name or name}-vars.fd"
        src_vars = MS_VARS if secure_boot else VARS
        if live:  # the installed system's boot entry lives in these variables; keep them after
            subprocess.run(["cp", src_vars, vars_file], check=True)
        args = [
            "qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "6", "-m", str(ram),
            "-machine", "q35", "-display", "none", "-monitor", "none",
            "-chardev", f"socket,id=ser,path={self.sock_path},server=on,wait=off", "-serial", "chardev:ser",
            # sb_capable: firmware that has Secure Boot, with no keys enrolled, so that it is off.
            "-drive", f"if=pflash,format=raw,readonly=on,file={MS_CODE if secure_boot or sb_capable else CODE}",
            "-drive", f"if=pflash,format=raw,file={vars_file}",
            "-nic", "user,model=virtio-net-pci", "-device", "virtio-rng-pci",
        ]
        if live:
            payload = f"media=cdrom,readonly=on,file={os.environ.get('PAYLOAD', work + '/payload.iso')}"
        if live and host:  # the portable drive; its boot loader starts it, as on a real PC
            args += ["-drive", payload, "-drive", f"if=none,id=host,file={host},format=qcow2"]
        elif live:
            iso, kernel, initrd, label = live_files(work, system)
            if LIVES[system]["usb"]:
                args += ["-drive", f"if=none,id=stick,format=raw,readonly=on,file={iso}",
                         "-device", "qemu-xhci", "-device", "usb-storage,drive=stick,removable=on"]
            else:
                args += ["-drive", f"media=cdrom,readonly=on,file={iso}"]
            args += [
                "-drive", payload,
                "-kernel", kernel, "-initrd", initrd, "-append", LIVES[system]["append"].format(label=label),
            ]
        if host or any(bus == "usb" for _, _, bus in disks):
            args += ["-device", "qemu-xhci,id=testxhci"]
        if host:  # bootindex: the scenario's disks may hold systems of their own
            args += ["-device", "usb-storage,bus=testxhci.0,drive=host,serial=portablehost,removable=on,bootindex=0"]
        for i, (path, fmt, bus) in enumerate(disks):
            device = (f"usb-storage,bus=testxhci.0,drive=d{i},serial=testusb{i},removable=on" if bus == "usb"
                      else f"virtio-blk-pci,drive=d{i},serial=testdisk{i}")
            args += ["-drive", f"if=none,id=d{i},file={path},format={fmt}", "-device", device]
        self.proc = subprocess.Popen(args, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
        self.sock = None
        for _ in range(100):
            try:
                self.sock = socket.socket(socket.AF_UNIX)
                self.sock.connect(self.sock_path)
                break
            except OSError:
                time.sleep(0.2)
        self.sock.settimeout(1)
        self.buf = ""

    def read(self, secs):
        end = time.time() + secs
        got = ""
        while time.time() < end:
            try:
                data = self.sock.recv(65536)
            except socket.timeout:
                continue
            if not data:
                break
            raw = data.decode("utf-8", "replace").replace("\r", "")
            text = ANSI.sub("", raw)
            self.log.write(text)
            self.log.flush()
            got += text
            self.buf += raw  # stripped in expect: a colour code can arrive in two pieces
        return got

    def expect(self, pattern, timeout):
        """Wait until pattern (regex) appears in the unread output; returns the text before it."""
        rx = re.compile(pattern)
        end = time.time() + timeout
        while time.time() < end:
            clean = ANSI.sub("", self.buf)
            m = rx.search(clean)
            if m:
                before, self.buf = clean[:m.start()], clean[m.end():]
                return before
            if self.proc.poll() is not None:
                raise RuntimeError("qemu exited: " + self.proc.stderr.read().decode()[-500:])
            self.read(1)
        raise TimeoutError(f"timed out waiting for {pattern!r}; last output:\n{self.buf[-1500:]}")

    def send(self, text):
        self.sock.sendall(text.encode())

    def login(self, prompt="localhost-live login: ", user="root", password=None, timeout=300, shell=r"[#$] ",
              become=None):
        self.expect(re.escape(prompt), timeout)
        self.send(user + "\n")
        if password:
            self.expect(r"Password: ", 30)
            self.send(password + "\n")
        self.expect(shell, 60)
        if become:
            self.send(become + "\n")
            self.expect(r"# ", 30)
        self.send("export PS1='VM# '; stty -echo cols 200\n")
        self.expect(r"VM# ", 30)

    def wait_exit(self, timeout=120):
        self.proc.wait(timeout)

    def run(self, cmd, timeout=600, show=True):
        """Runs a command; returns (exit status, output). Output is echoed as it arrives."""
        tag = f"__END{int(time.time() * 1000)}__"
        self.send(f"{cmd}\necho {tag}$?\n")
        out = ""
        rx = re.compile(tag + r"(\d+)")
        end = time.time() + timeout
        while time.time() < end:
            chunk = self.read(2)
            if show and chunk:
                print(chunk.replace(tag, ""), end="", flush=True)
            out += chunk
            m = rx.search(out)
            if m:
                self.buf = ""
                return int(m.group(1)), out[:m.start()]
            if self.proc.poll() is not None:
                raise RuntimeError("qemu exited early")
        raise TimeoutError(f"command timed out: {cmd}\n{out[-1500:]}")

    def stop(self):
        if self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(20)
            except subprocess.TimeoutExpired:
                self.proc.kill()
