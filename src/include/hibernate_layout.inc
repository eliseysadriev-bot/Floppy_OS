; The first 64 MiB remain the FSM3 volume. A provisioned image has a
; signature sector, a commit sector and room for the session after it.
HB_VOLUME_BYTES equ 64 * 1024 * 1024
HB_DISK_BYTES   equ 128 * 1024 * 1024
HB_LAYOUT_LBA   equ HB_VOLUME_BYTES / 512
HB_COMMIT_LBA   equ HB_LAYOUT_LBA + 1
HB_DATA_LBA     equ HB_LAYOUT_LBA + 2
HB_LAYOUT_MAGIC equ 'FHSP'
