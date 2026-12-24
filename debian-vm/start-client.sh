#!/bin/bash
set -euo pipefail

VM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PID_FILE="$VM_DIR/client-vm.pid"
LOG_FILE="$VM_DIR/client-vm.log"
IMAGE="$VM_DIR/debian-13-client-base.qcow2"

if [ -f "$PID_FILE" ] && kill -0 "$(cat "$PID_FILE")" 2>/dev/null; then
  echo "Client VM is already running (PID $(cat "$PID_FILE"))."
  exit 0
fi

if ! ss -ltn | grep -q '127.0.0.1:12345'; then
  echo "Start the server VM first; it provides the isolated LAN socket." >&2
  exit 1
fi

if [ ! -f "$IMAGE" ]; then
  echo "Missing client base image: $IMAGE" >&2
  echo "Download a clean Debian cloud image to that path before starting the client." >&2
  exit 1
fi

if [ ! -f "$VM_DIR/client-disk.qcow2" ]; then
  qemu-img create -f qcow2 -F qcow2 -b "$IMAGE" "$VM_DIR/client-disk.qcow2"
fi

rm -f "$PID_FILE"
sed "s|SSH_PUBLIC_KEY|$(cat "$HOME/.ssh/debian-vm.pub")|" \
  "$VM_DIR/client-user-data" > "$VM_DIR/client-user-data.generated"
chmod 600 "$VM_DIR/client-user-data.generated"
sudo -A cloud-localds \
  --network-config="$VM_DIR/client-network-config" \
  "$VM_DIR/client-cloud-init.img" \
  "$VM_DIR/client-user-data.generated" \
  "$VM_DIR/client-meta-data"

sudo -A qemu-system-x86_64 \
  -name debian-client \
  -machine accel=kvm \
  -cpu host \
  -smp 1 \
  -m 1024 \
  -drive "file=$VM_DIR/client-disk.qcow2,if=virtio,format=qcow2" \
  -drive "file=$VM_DIR/client-cloud-init.img,if=virtio,format=raw" \
  -netdev "socket,id=lan,connect=127.0.0.1:12345" \
  -device virtio-net-pci,netdev=lan,mac=52:54:00:30:00:09 \
  -display none \
  -serial "file:$LOG_FILE" \
  -monitor none \
  -daemonize \
  -pidfile "$PID_FILE"

echo "Client VM started."
echo "Private LAN: 192.168.30.9/24"
echo "Connect through the server: ssh -i $HOME/.ssh/debian-vm -o 'ProxyCommand=ssh -i $HOME/.ssh/debian-vm -p 2223 -W %h:%p debian@127.0.0.1' debian@192.168.30.9"
