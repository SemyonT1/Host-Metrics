variable "rocky_iso_path" {
  type        = string
  description = "path to the Rocky Linux ISO from WSL"
}

resource "terraform_data" "virtualbox_check" {

  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = "'/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe' list vms"
  }

}
resource "terraform_data" "rocky_vm" {
  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = "'/mnt/c/Program Files/Oracle/VirtualBox/VboxManage.exe' createvm --name Rocky_Terraform_final --register"
  }
}
resource "terraform_data" "rocky_vm_hardware" {
  depends_on = [terraform_data.rocky_vm]
  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = "'/mnt/c/Program Files/Oracle/VirtualBox/VboxManage.exe' modifyvm Rocky_Terraform_final --cpus 2 --memory 2048"
  }
}
resource "terraform_data" "rocky_vm_storage" {
  depends_on = [terraform_data.rocky_vm_hardware]
  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]

    environment = {
      ROCKY_ISO_PATH = var.rocky_iso_path
    }
    command = <<-SHELL
      set -e
      vbox='/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe'
      vm='Rocky_Terraform_final'
      disk='C:/Users/sam/Rocky_Terraform_final.vdi'
      test -f "$ROCKY_ISO_PATH" || { echo "ISO not found: $ROCKY_ISO_PATH" >&2; exit 1; }
      iso="$(wslpath -w "$ROCKY_ISO_PATH")"
      "$vbox" createmedium disk --filename "$disk" --size 30720 --format VDI --variant Standard
      "$vbox" storagectl "$vm" --name SATA --add sata --portcount 2
      "$vbox" storageattach "$vm" --storagectl SATA --port 0 --device 0 --type hdd --medium "$disk"
      "$vbox" storageattach "$vm" --storagectl SATA --port 1 --device 0 --type dvddrive --medium "$iso"
      "$vbox" modifyvm "$vm" --boot1 dvd --boot2 disk
    SHELL

  }
}
resource "terraform_data" "rocky_vm_network" {
  depends_on = [terraform_data.rocky_vm_storage]
  provisioner "local-exec" {
    interpreter = ["/bin/sh", "-c"]
    command     = "'/mnt/c/Program Files/Oracle/VirtualBox/VBoxManage.exe' modifyvm Rocky_Terraform_final --nic1=nat --cable-connected1=on --nic2=hostonly --host-only-adapter2='VirtualBox Host-Only Ethernet Adapter' --cable-connected2=on"
  }
}
resource "terraform_data" "rocky_vm_install" {
  depends_on = [terraform_data.rocky_vm_network]
  provisioner "local-exec" {
    working_dir = path.module
    command     = "sh ./install-rocky.sh Rocky_Terraform_final"
  }
}

