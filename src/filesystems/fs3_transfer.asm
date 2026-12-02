; Stream a regular file between mounted FSM3 volumes.
; ESI=name, EAX=source parent, EDX=destination parent,
; BL/BH=source/destination slots, CH=entry kind (1 file).
fs3_paste_from:
    pushad
    push dword [fs3_folder_id]
    cmp bl, DT_N
    jae .bad
    cmp bh, DT_N
    jae .bad
    cmp ch, 1
    jne .bad
    cmp eax, 1024
    ja .bad
    cmp edx, 1024
    ja .bad
    cmp byte [fs3sw_active], 0
    jne .bad
    mov [fs3cp_srcslot], bl
    mov [fs3cp_dstslot], bh
    mov [fs3cp_name], esi
    mov [fs3cp_srcparent], eax
    mov [fs3cp_dstparent], edx
    mov byte [fs3cp_between], 1
    call fs3cp_source
    jc .bad
    call fs3sr_open
    jc .bad
    call fs3cp_copy_opened
    jmp .done
.bad:
    stc
.done:
    pop dword [fs3_folder_id]
    popad
    ret

; Each stream validates the drive, base and length before accessing data.
fs3cp_source:
    cmp byte [fs3cp_between], 0
    je .ok
    mov al, [fs3cp_srcslot]
    call fs_setdisk
    jc .bad
    mov eax, [fs3cp_srcparent]
    mov [fs3_folder_id], eax
.ok:
    clc
    ret
.bad:
    stc
    ret

fs3cp_destination:
    cmp byte [fs3cp_between], 0
    je .parent
    mov al, [fs3cp_dstslot]
    call fs_setdisk
    jc .bad
.parent:
    mov eax, [fs3cp_dstparent]
    mov [fs3_folder_id], eax
    clc
    ret
.bad:
    stc
    ret

fs3cp_between   db 0
fs3cp_srcslot   db 0
fs3cp_dstslot   db 0
fs3cp_srcparent dd 0
