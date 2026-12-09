; Standalone BIOS/VBE capability and real framebuffer integration probe.
org 0x7C00
bits 16
    cli
    xor ax,ax
    mov ds,ax
    mov es,ax
    mov ss,ax
    mov sp,0x7C00
    sti
    mov [drive],dl
    mov bx,0x7E00
    mov ax,0x0207
    mov cx,2
    xor dh,dh
    int 0x13
    jc failure
    jmp stage
failure:
    mov al,'!'
    mov ah,0x0E
    int 0x10
    cli
    hlt
    jmp $-1
drive db 0
times 510-($-$$) db 0
dw 0xAA55
stage:
    xor ax,ax
    mov es,ax
    mov di,0x5000
    mov dword [es:di],'VBE2'
    mov ax,0x4F00
    int 0x10
    cmp ax,0x004F
    jne failure
    mov si,[0x500E]
    mov ax,[0x5010]
    mov fs,ax
    mov ax,0x1000
    mov es,ax
    mov dword [es:0],'VBET'
    mov word [es:4],0
    mov di,16
.next:
    mov cx,[fs:si]
    add si,2
    cmp cx,0xFFFF
    je .done
    push fs
    push si
    push es
    push di
    push cx
    xor ax,ax
    mov es,ax
    mov di,0x5200
    mov ax,0x4F01
    int 0x10
    pop cx
    pop di
    pop es
    pop si
    pop fs
    cmp ax,0x004F
    jne .next
    cmp word [es:4],120
    jae .done
    mov [es:di],cx
    mov ax,[0x5212]
    mov [es:di+2],ax
    mov ax,[0x5214]
    mov [es:di+4],ax
    mov al,[0x5219]
    mov [es:di+6],al
    mov al,[0x521B]
    mov [es:di+7],al
    mov ax,[0x5200]
    mov [es:di+8],ax
    mov ax,[0x5210]
    mov [es:di+10],ax
    mov eax,[0x5228]
    mov [es:di+12],eax
    test word [0x5200],0x80
    jz .store
    cmp word [0x5212],1024
    jne .store
    cmp word [0x5214],768
    jne .store
    mov al,[configuration+4]
    cmp [0x5219],al
    jne .store
    mov [chosen],cx
    mov eax,[0x5228]
    mov [framebuffer],eax
    mov ax,[0x5210]
    mov [stride],ax
.store:
    add di,16
    inc word [es:4]
    jmp .next
.done:
    mov bx,[chosen]
    test bx,bx
    jz failure
    or bx,0x4000
    mov ax,0x4F02
    int 0x10
    cmp ax,0x004F
    jne failure
    cmp byte [configuration+4],8
    jne .protected
    mov dx,0x3C8
    xor al,al
    out dx,al
    inc dx
    xor bx,bx
.palette:
    mov ax,bx
    shr ax,5
    imul ax,9
    out dx,al
    mov ax,bx
    shr ax,2
    and ax,7
    imul ax,9
    out dx,al
    mov ax,bx
    and ax,3
    imul ax,21
    out dx,al
    inc bx
    cmp bx,256
    jb .palette
.protected:
    cli
    lgdt [gdtr]
    mov eax,cr0
    or al,1
    mov cr0,eax
    jmp 8:protected
configuration db 'VCFG',8
chosen dw 0
stride dw 0
framebuffer dd 0
align 8
gdt dq 0,0x00CF9A000000FFFF,0x00CF92000000FFFF
gdtr dw 23
    dd gdt
bits 32
protected:
    mov ax,16
    mov ds,ax
    mov es,ax
    mov ss,ax
    mov esp,0x90000
    mov edi,[framebuffer]
    movzx ebp,word [stride]
    xor ebx,ebx
.row:
    push edi
    xor ecx,ecx
.pixel:
    cmp byte [configuration+4],8
    jne .rgb
    mov eax,ecx
    mov [edi],al
    inc edi
    jmp .next
.rgb:
    mov eax,ecx
    shr eax,2
    shl eax,16
    mov edx,ebx
    imul edx,255
    push eax
    mov eax,edx
    xor edx,edx
    push ecx
    mov ecx,767
    div ecx
    pop ecx
    shl eax,8
    mov edx,eax
    pop eax
    or eax,edx
    lea edx,[ecx+ebx]
    and edx,255
    or eax,edx
    mov [edi],eax
    add edi,4
.next:
    inc ecx
    cmp ecx,1024
    jb .pixel
    pop edi
    add edi,ebp
    inc ebx
    cmp ebx,768
    jb .row
    mov dword [0x10008],'DONE'
.halt:
    hlt
    jmp .halt
times 4096-($-$$) db 0
