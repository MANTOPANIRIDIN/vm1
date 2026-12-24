#!/bin/bash
set -e

VM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PID_FILE="$VM_DIR/debian-vm.pid"
LOG_FILE="$VM_DIR/debian-vm.log"

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  echo "Debian VM is already running (PID $(cat "$PID_FILE"))."
  exit 0
fi

rm -f "$PID_FILE"
PUBKEY_FILE="$HOME/.ssh/debian-vm.pub"
if [ ! -r "$PUBKEY_FILE" ]; then
  echo "Missing SSH public key: $PUBKEY_FILE" >&2
  exit 1
fi
sed "s|SSH_PUBLIC_KEY|$(cat "$PUBKEY_FILE")|" \
  "$VM_DIR/user-data" > "$VM_DIR/user-data.generated"
chmod 600 "$VM_DIR/user-data.generated"
sudo -A cloud-localds "$VM_DIR/cloud-init.img" "$VM_DIR/user-data.generated" "$VM_DIR/meta-data"
sudo -A qemu-system-x86_64 \
  -name debian-vm \
  -machine accel=kvm \
  -cpu host \
  -smp 2 \
  -m 2048 \
  -drive "file=$VM_DIR/debian-13-genericcloud-amd64.qcow2,if=virtio,format=qcow2" \
  -drive "file=$VM_DIR/cloud-init.img,if=virtio,format=raw" \
  -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:2223-:22" \
  -device virtio-net-pci,netdev=net0 \
  -netdev "socket,id=lan,listen=127.0.0.1:12345" \
  -device virtio-net-pci,netdev=lan,mac=52:54:00:30:00:08 \
  -display none \
  -serial "file:$LOG_FILE" \
  -monitor none \
  -daemonize \
  -pidfile "$PID_FILE"

echo "Debian VM started."
echo "SSH: ssh -i $HOME/.ssh/debian-vm -p 2223 debian@127.0.0.1"
echo "Private LAN: 192.168.30.8/24"
