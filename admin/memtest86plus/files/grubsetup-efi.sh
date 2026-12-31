#!/bin/sh
sed -i "/^menuentry 'Memory Tester (memtest86+) for EFI' {/,/^}/d" /boot/grub/grub.cfg
cat /etc/grub.d/60_memtest86-efi >> /boot/grub/grub.cfg
exit 0
