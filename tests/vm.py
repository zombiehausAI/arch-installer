#!/usr/bin/env python3
"""Boots the Fedora live ISO in KVM on image files only, and drives it over the serial console.

usage: vm.py WORKDIR SCENARIO [--keep]
Everything the VM can touch is a file under WORKDIR; no host disk is ever attached.
"""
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


class Vm:
    def __init__(self, work, name, disks, secure_boot=False, ram=6144, live=True, vars_name=None):
        self.work, self.name = work, name
        self.sock_path = f"{work}/{name}.sock"
        self.log = open(f"{work}/{name}.log", "w")
        vars_file = f"{work}/{vars_name or name}-vars.fd"
        src_vars = MS_VARS if secure_boot else VARS
        if live:  # the installed system's boot entry lives in these variables; keep them after
            subprocess.run(["cp", src_vars, vars_file], check=True)
        boot = f"{work}/boot/boot/x86_64/loader"
        args = [
            "qemu-system-x86_64", "-enable-kvm", "-cpu", "host", "-smp", "6", "-m", str(ram),
            "-machine", "q35", "-display", "none", "-monitor", "none",
            "-chardev", f"socket,id=ser,path={self.sock_path},server=on,wait=off", "-serial", "chardev:ser",
            "-drive", f"if=pflash,format=raw,readonly=on,file={MS_CODE if secure_boot else CODE}",
            "-drive", f"if=pflash,format=raw,file={vars_file}",
            "-nic", "user,model=virtio-net-pci", "-device", "virtio-rng-pci",
        ]
        if live:
            args += [
                "-drive", f"media=cdrom,readonly=on,file={work}/../images/Fedora-Workstation-Live-45-1.4.x86_64.iso",
                "-drive", f"media=cdrom,readonly=on,file={os.environ.get('PAYLOAD', work + '/payload.iso')}",
                "-kernel", f"{boot}/linux", "-initrd", f"{boot}/initrd",
                "-append", "root=live:CDLABEL=Fedora-WS-Live-45 rd.live.image console=ttyS0 "
                           "systemd.unit=multi-user.target rd.plymouth=0 plymouth.enable=0",
            ]
        for i, (path, fmt) in enumerate(disks):
            args += ["-drive", f"if=none,id=d{i},file={path},format={fmt}",
                     "-device", f"virtio-blk-pci,drive=d{i},serial=testdisk{i}"]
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
            text = ANSI.sub("", data.decode("utf-8", "replace")).replace("\r", "")
            self.log.write(text)
            self.log.flush()
            got += text
            self.buf += text
        return got

    def expect(self, pattern, timeout):
        """Wait until pattern (regex) appears in the unread output; returns the text before it."""
        rx = re.compile(pattern)
        end = time.time() + timeout
        while time.time() < end:
            m = rx.search(self.buf)
            if m:
                before, self.buf = self.buf[:m.start()], self.buf[m.end():]
                return before
            if self.proc.poll() is not None:
                raise RuntimeError("qemu exited: " + self.proc.stderr.read().decode()[-500:])
            self.read(1)
        raise TimeoutError(f"timed out waiting for {pattern!r}; last output:\n{self.buf[-1500:]}")

    def send(self, text):
        self.sock.sendall(text.encode())

    def login(self, prompt="localhost-live login: ", user="root", password=None, timeout=300, shell=r"[#$] "):
        self.expect(re.escape(prompt), timeout)
        self.send(user + "\n")
        if password:
            self.expect(r"Password: ", 30)
            self.send(password + "\n")
        self.expect(shell, 60)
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
