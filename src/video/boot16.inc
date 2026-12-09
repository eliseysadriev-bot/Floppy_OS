; Included in the final three reserved sectors of the compatibility extension.
; BIOS copies these bytes to 0000:6000 before entering protected mode.
bits 16
video_boot_start:
%define VB(x) (x-video_boot_start+VIDEO_BOOT_ADDR)
    pushad
    push ds
    push es
    push fs
    xor ax,ax
    mov ds,ax
    mov es,ax
    mov di,VIDEO_BOOT_INFO
    mov cx,1024/2
    rep stosw
    mov byte [VIDEO_BOOT_INFO+25],dl
    mov word [VIDEO_BOOT_INFO+8],1024
    mov word [VIDEO_BOOT_INFO+10],768
    mov byte [VIDEO_BOOT_INFO+6],3
    mov word [VIDEO_BOOT_INFO+20],100
    mov word [VIDEO_BOOT_INFO+22],100
    mov word [VIDEO_BOOT_INFO+14],0xFFFF
    ; Below the required RAM, retain the established graphics/text fallback.
    cmp word [BOOT_RAM_TAG],BOOT_RAM_VALID
    jne .fallback
    cmp dword [BOOT_RAM_KB],96*1024-256
    jb .fallback
    mov si,VB(video_settings_dap)
    mov ah,0x42
    int 0x13
    jc .enumerate
    cmp dword [0x7200+160],'VIEW'
    jne .enumerate
    cmp byte [0x7200+164],1
    jne .enumerate
    cmp byte [0x7200+166],2
    jne .config
    mov al,[0x7200+174]
    mov [0x7200+165],al
    mov al,[0x7200+175]
    mov [0x7200+167],al
    mov eax,[0x7200+176]
    mov [0x7200+168],eax
    mov ax,[0x7200+180]
    mov [0x7200+172],ax
    mov byte [0x7200+166],0
    call .save
.config:
    mov al,[0x7200+165]
    cmp al,4
    ja .enumerate
    mov [VIDEO_BOOT_INFO+6],al
    mov eax,[0x7200+168]
    mov [VIDEO_BOOT_INFO+8],eax
    movzx ax,byte [0x7200+167]
    mov [VIDEO_BOOT_INFO+20],ax
    mov ax,[0x7200+172]
    mov [VIDEO_BOOT_INFO+22],ax
    cmp byte [0x7200+166],1
    jne .enumerate
    mov byte [0x7200+166],2
    mov byte [VIDEO_BOOT_INFO+24],1
    call .save
.enumerate:
    mov di,0x5000
    mov dword [di],'VBE2'
    mov ax,0x4F00
    int 0x10
    cmp ax,0x004F
    jne .fallback
    mov si,[0x500E]
    mov ax,[0x5010]
    mov fs,ax
.next:
    mov cx,[fs:si]
    add si,2
    cmp cx,0xFFFF
    je .choose
    push fs
    push si
    push cx
    xor ax,ax
    mov es,ax
    mov di,0x5200
    mov ax,0x4F01
    int 0x10
    pop cx
    pop si
    pop fs
    cmp ax,0x004F
    jne .next
    mov ax,[0x5200]
    and ax,0x91
    cmp ax,0x91
    jne .next
    cmp dword [0x5228],0
    je .next
    cmp word [0x5212],320
    jb .next
    cmp word [0x5212],1024
    ja .next
    cmp word [0x5214],200
    jb .next
    cmp word [0x5214],768
    ja .next
    mov al,[0x5219]
    cmp al,8
    je .record
    cmp al,24
    je .record
    cmp al,32
    jne .next
.record:
    mov bx,[VIDEO_BOOT_INFO+4]
    cmp bx,48
    jae .next
    shl bx,4
    add bx,VIDEO_BOOT_MODES
    mov [bx],cx
    mov eax,[0x5212]
    mov [bx+2],eax
    mov al,[0x5219]
    mov [bx+6],al
    shr al,3
    mov [bx+7],al
    mov ax,[0x5210]
    mov [bx+8],ax
    mov ax,[0x5200]
    mov [bx+10],ax
    mov eax,[0x5228]
    mov [bx+12],eax
    inc word [VIDEO_BOOT_INFO+4]
    jmp .next
.choose:
    call .find
    jnc .set
    mov word [VIDEO_BOOT_INFO+8],800
    mov word [VIDEO_BOOT_INFO+10],600
    mov byte [VIDEO_BOOT_INFO+6],2
    mov byte [VIDEO_BOOT_INFO+24],0
    call .find
    jc .fallback
.set:
    mov bx,[VIDEO_BOOT_INFO+14]
    or bx,0x4000
    mov ax,0x4F02
    int 0x10
    cmp ax,0x004F
    jne .fallback
    mov dword [VIDEO_BOOT_INFO],'VDSP'
    jmp .return
.find:
    mov di,VIDEO_BOOT_MODES
    mov cx,[VIDEO_BOOT_INFO+4]
.search:
    test cx,cx
    jz .absent
    mov eax,[VIDEO_BOOT_INFO+8]
    cmp eax,[di+2]
    jne .skip
    mov al,[di+6]
    cmp byte [VIDEO_BOOT_INFO+6],4
    je .truecolor
    cmp al,8
    jne .skip
    jmp .found
.truecolor:
    cmp al,32
    je .found
    cmp al,24
    jne .skip
.found:
    mov [VIDEO_BOOT_INFO+7],al
    mov ax,[di]
    mov [VIDEO_BOOT_INFO+14],ax
    mov ax,[di+8]
    mov [VIDEO_BOOT_INFO+12],ax
    mov eax,[di+12]
    mov [VIDEO_BOOT_INFO+16],eax
    clc
    ret
.skip:
    add di,16
    dec cx
    jmp .search
.absent:
    stc
    ret
.save:
    pushad
    mov dl,[VIDEO_BOOT_INFO+25]
    mov si,VB(video_settings_dap)
    mov ax,0x4300
    int 0x13
    popad
    ret
.fallback:
    mov dword [VIDEO_BOOT_INFO],0
    mov ax,0x6A
    int 0x10
.return:
    pop fs
    pop es
    pop ds
    popad
    retf
align 4
video_settings_dap db 16,0
    dw 1
    dw 0x7200,0
    dq 482
%undef VB
bits 32
