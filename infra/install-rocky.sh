#!/bin/sh
set -eu

vbox='/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe'
vm="$1"

"$vbox" startvm "$vm" --type headless

# Ждём до 30 минут после выключения ВМ
for attempt in $(seq 1 180); do
    info=$("$vbox" showvminfo "$vm" --machinereadable)

    if printf '%s\n' "$info" | tr -d '\r' | grep -qx 'VMState="poweroff"'; then
        "$vbox" storageattach "$vm" --storagectl SATA --port 1 --device 0 \
            --type dvddrive --medium emptydrive
        "$vbox" modifyvm "$vm" --boot1 disk --boot2 none
        "$vbox" startvm "$vm" --type headless
        exit 0
    fi

    sleep 10
done

echo "VM did not power off within 30 minutes: $vm" >&2
exit 1
