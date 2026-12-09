; Keep the loader's fixed far-call entry, then continue boot immediately.
; The selected BIOS drive is still handed to the protected-mode kernel.
times 0x1F400 - ($ - $$) db 0
bits 16
bm_base:
    push es
    xor ax,ax
    mov es,ax
    mov [es:0x4F1],dl
    mov byte [es:0x4F0],0
    pop es
    retf
bits 32
