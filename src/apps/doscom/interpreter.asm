; Bounded 8086 execution. No guest instruction executes on the host CPU.
; All guest memory references are checked against the private 64 KiB arena.
G_AX equ COM_STATE+0x100
G_CX equ G_AX+2
G_DX equ G_AX+4
G_BX equ G_AX+6
G_SP equ G_AX+8
G_BP equ G_AX+10
G_SI equ G_AX+12
G_DI equ G_AX+14
G_ES equ G_AX+16
G_CS equ G_AX+18
G_SS equ G_AX+20
G_DS equ G_AX+22
G_IP equ G_AX+24
G_FL equ G_AX+26
g_start equ COM_STATE+0x120
g_seg equ COM_STATE+0x124
g_width equ COM_STATE+0x128
g_reg equ COM_STATE+0x12C
g_rm equ COM_STATE+0x130
g_dst equ COM_STATE+0x134
g_src equ COM_STATE+0x138
g_op equ COM_STATE+0x13C
g_rep equ COM_STATE+0x140
g_fault equ COM_STATE+0x144
g_wait equ COM_STATE+0x148
g_key equ COM_STATE+0x14C
g_col equ COM_STATE+0x150
g_row equ COM_STATE+0x154
g_changed equ COM_STATE+0x158
g_budget equ COM_STATE+0x15C
g_steps equ COM_STATE+0x160
g_modrm equ COM_STATE+0x164
g_tmp equ COM_STATE+0x168

; A fault unwinds only this execution slice, retaining the exact offending IP.
g_bad:
    mov byte [g_fault], 1
    mov byte [c_dialog], 2
    mov byte [g_changed], 1
    call comx_speaker
    mov esp, [g_slice_sp]
    ret

g_fetch:
    movzx ebx, word [G_IP]
    movzx eax, word [G_CS]
    sub eax, 0x1000
    shl eax, 4
    add ebx, eax
    cmp ebx, 65536
    jae g_bad
    movzx eax, byte [COM_MEMORY+ebx]
    inc word [G_IP]
    ret
g_word:
    call g_fetch
    push eax
    call g_fetch
    shl eax, 8
    pop ebx
    or eax, ebx
    ret
g_immediate:
    cmp byte [g_width], 0
    jne g_word
    jmp g_fetch

; EAX register number, result EDI pointer. Byte registers include AH..BH.
g_regptr:
    cmp byte [g_width], 0
    jne .word
    cmp eax, 4
    jb .word
    sub eax, 4
    lea edi, [G_AX+eax*2+1]
    ret
.word:lea edi, [G_AX+eax*2]
    ret
g_load:
    movzx eax, byte [edi]
    cmp byte [g_width], 0
    je .r
    movzx eax, word [edi]
.r: ret
g_store:
    cmp edi, COM_FONT
    jb .write
    cmp edi, COM_FONT+1024
    jb g_bad
.write:
    mov [edi], al
    cmp byte [g_width], 0
    je .r
    mov [edi], ax
.r: ret

; EAX offset, EDX segment -> EDI validated pointer, word never crosses arena.
g_address:
    shl edx, 4
    add eax, edx
    movzx ebx, byte [g_width]
    cmp eax, 0x90000
    jb .normal
    cmp eax, 0xA0000
    jae .normal
    mov edx, eax
    add edx, ebx
    cmp edx, 0xA0000
    jae g_bad
    sub eax, 0x90000
    lea edi, [COM_EXTRA+eax]
    ret
.normal:
    cmp eax, 0xFFA6E
    jb .video
    mov edx, eax
    add edx, ebx
    cmp edx, 0xFFA6E+1024
    jae g_bad
    sub eax, 0xFFA6E
    lea edi, [COM_FONT+eax]
    ret
.video:
    cmp byte [g_video], 0x13
    jne .ram
    cmp eax, 0xA0000
    jb .ram
    mov edx, eax
    add edx, ebx
    cmp edx, 0xB0000
    jae g_bad
    sub eax, 0xA0000
    lea edi, [COM_VRAM+eax]
    ; Includes uncommon write instructions which bypass g_store.
    mov byte [g_vdirty], 1
    ret
.ram:
    sub eax, 0x10000
    mov edx, eax
    add edx, ebx
    cmp edx, 65536
    jae g_bad
    lea edi, [COM_MEMORY+eax]
    ret

g_decode:
    call g_fetch
    mov [g_modrm], eax
    mov ebx, eax
    shr eax, 3
    and eax, 7
    mov [g_reg], eax
    call g_regptr
    mov [g_src], edi
    mov eax, ebx
    and eax, 7
    cmp ebx, 0xC0
    jb .memory
    call g_regptr
    mov [g_rm], edi
    ret
.memory:
    mov edx, [g_seg]
    cmp eax, 6
    jne .base
    test ebx, 0xC0
    jnz .base
    push edx
    call g_word
    pop edx
    jmp .segment
.base:
    movzx ecx, byte [g_ea+eax]
    movzx ecx, word [G_AX+ecx*2]
    movzx esi, byte [g_ea+eax+8]
    cmp esi, 255
    je .one
    movzx esi, word [G_AX+esi*2]
    add ecx, esi
.one:
    cmp edx, -1
    jne .displacement
    mov edx, 3
    cmp eax, 2
    je .ss
    cmp eax, 3
    je .ss
    cmp eax, 6
    jne .displacement
.ss:mov edx, 2
.displacement:
    mov eax, [g_modrm]
    and eax, 0xC0
    push ecx
    push edx
    cmp eax, 0x40
    je .disp8
    cmp eax, 0x80
    je .disp16
    xor eax, eax
    jmp .dispdone
.disp8:
    call g_fetch
    movsx eax, al
    jmp .dispdone
.disp16:
    call g_word
.dispdone:
    pop edx
    pop ecx
    add eax, ecx
    and eax, 65535
.segment:
    mov [g_tmp], eax
    cmp byte [g_op], 0x8D
    je .lea
    cmp edx, -1
    jne .chosen
    mov edx, 3
.chosen:
    movzx edx, word [G_ES+edx*2]
    call g_address
    mov [g_rm], edi
    ret
.lea:
    lea edi, [COM_MEMORY+eax]
    mov [g_rm], edi
    ret
g_ea db 3,3,5,5,6,7,5,3, 6,7,6,7,255,255,255,255

; ALU group index EBP, EAX=left, EDX=right. Host flags are captured at
; guest operand width; only arithmetic guest flags change (CF/PF/AF/ZF/SF/OF).
g_alu:
    cmp ebp, 0
    je .add
    cmp ebp, 1
    je .or
    cmp ebp, 2
    je .adc
    cmp ebp, 3
    je .sbb
    cmp ebp, 4
    je .and
    cmp ebp, 6
    je .xor
    cmp byte [g_width], 0
    je .sub8
    sub ax, dx
    jmp .flags
.sub8:sub al, dl
    jmp .flags
%macro G_ALU 2
.%1:
    cmp byte [g_width], 0
    je .%1b
    %2 ax, dx
    jmp .flags
.%1b:
    %2 al, dl
    jmp .flags
%endmacro
    G_ALU add, add
    G_ALU or, or
    G_ALU and, and
    G_ALU xor, xor
.adc:
    cmp byte [g_width], 0
    je .adcb
    bt word [G_FL], 0
    adc ax, dx
    jmp .flags
.adcb:
    bt word [G_FL], 0
    adc al, dl
    jmp .flags
.sbb:
    cmp byte [g_width], 0
    je .sbbb
    bt word [G_FL], 0
    sbb ax, dx
    jmp .flags
.sbbb:
    bt word [G_FL], 0
    sbb al, dl
.flags:
    pushfd
    pop ecx
    and ecx, 0x8D5
    and word [G_FL], ~0x8D5
    or [G_FL], cx
    ret

g_push:
    sub word [G_SP], 2
    push eax
    movzx eax, word [G_SP]
    movzx edx, word [G_SS]
    mov byte [g_width], 1
    call g_address
    pop eax
    mov [edi], ax
    ret
g_pop:
    movzx eax, word [G_SP]
    movzx edx, word [G_SS]
    mov byte [g_width], 1
    call g_address
    movzx eax, word [edi]
    add word [G_SP], 2
    ret

g_slice:
    mov [g_slice_sp], esp
    call comx_tick
    cmp byte [com_yield], 0
    jne .resume
    mov dword [g_budget], 2000
    cmp byte [g_video], 0x13
    jne .resume
    mov dword [g_budget], 100000
.resume:
    mov byte [com_yield], 0
    mov dword [COM_STATE+0x1C4], 1024
    jmp .next
.yield:
    mov byte [com_yield], 1
    ret
.next:
    cmp byte [g_wait], 0
    jne .done
    cmp byte [com_active], 0
    je .done
    cmp byte [g_fault], 0
    jne .done
    cmp dword [g_budget], 0
    jle .done
    dec dword [COM_STATE+0x1C4]
    js .yield
    dec dword [g_budget]
    inc dword [g_steps]
    mov ax, [G_IP]
    mov [g_start], ax
    mov dword [g_seg], -1
    mov dword [g_rep], 0
    mov ecx, 16
.prefix:
    push ecx
    call g_fetch
    pop ecx
    dec ecx
    jz g_bad
    cmp al, 0x26
    je .es
    cmp al, 0x2E
    je .cs
    cmp al, 0x36
    je .ss
    cmp al, 0x3E
    je .ds
    cmp al, 0xF2
    je .rep
    cmp al, 0xF3
    jne .opcode
.rep:mov [g_rep], eax
    jmp .prefix
.es:mov dword [g_seg], 0
    jmp .prefix
.cs:mov dword [g_seg], 1
    jmp .prefix
.ss:mov dword [g_seg], 2
    jmp .prefix
.ds:mov dword [g_seg], 3
    jmp .prefix
.opcode:
    mov [g_op], eax
    mov ebx, eax
    and ebx, 1
    mov [g_width], bl
    cmp eax, 0x40
    jb .arithmetic
    cmp eax, 0x60
    jb .regops
    cmp eax, 0x70
    jb .special
    cmp eax, 0x80
    jb .jcc
    cmp eax, 0x84
    jb .group1
    cmp eax, 0x90
    jb .moves
    cmp eax, 0x98
    jb .xchgax
    cmp eax, 0xA0
    jb .special
    cmp eax, 0xA4
    jb .moffs
    cmp eax, 0xA8
    jb .string
    cmp eax, 0xAA
    jb .testax
    cmp eax, 0xB0
    jb .string
    cmp eax, 0xC0
    jb .movimm
    jmp .special
.arithmetic:
    mov ebx, eax
    and ebx, 7
    cmp ebx, 5
    ja .special
    shr eax, 3
    mov ebp, eax
    cmp ebx, 4
    jae .accumulator
    call g_decode
    mov edi, [g_rm]
    mov esi, [g_src]
    test byte [g_op], 2
    jz .operate
    xchg esi, edi
    jmp .operate
.accumulator:
    call g_immediate
    mov edx, eax
    mov edi, G_AX
    call g_load
    jmp .calc
.operate:
    mov [g_dst], edi
    push edi
    mov edi, esi
    call g_load
    mov edx, eax
    pop edi
    call g_load
.calc:
    mov [g_dst], edi
    call g_alu
    cmp ebp, 7
    je .next
    mov edi, [g_dst]
    call g_store
    jmp .next
.group1:
    cmp eax, 0x82
    je g_bad
    call g_decode
    mov ebp, [g_reg]
    cmp byte [g_op], 0x83
    jne .ordinaryimm
    call g_fetch
    movsx eax, al
    jmp .immready
.ordinaryimm:call g_immediate
.immready:
    mov edx, eax
    mov edi, [g_rm]
    call g_load
    jmp .calc
.regops:
    mov byte [g_width], 1
    and eax, 7
    call g_regptr
    mov ebx, [g_op]
    cmp ebx, 0x50
    jae .pushpop
    push word [G_FL]
    call g_load
    mov edx, 1
    xor ebp, ebp
    cmp byte [g_op], 0x48
    jb .increment
    mov ebp, 5
.increment:
    mov [g_dst], edi
    call g_alu
    mov edi, [g_dst]
    call g_store
    pop ax
    and ax, 1
    and word [G_FL], ~1
    or [G_FL], ax
    jmp .next
.pushpop:
    cmp ebx, 0x58
    jae .popreg
    movzx eax, word [edi]
    call g_push
    jmp .next
.popreg:
    push edi
    call g_pop
    pop edi
    mov [edi], ax
    jmp .next
.movimm:
    sub eax, 0xB0
    mov ebx, eax
    shr ebx, 3
    mov [g_width], bl
    and eax, 7
    call g_regptr
    push edi
    call g_immediate
    pop edi
    call g_store
    jmp .next
.moves:
    cmp eax, 0x89
    jne .ordinarymove
    call comx_block
    jc .next
    mov eax, [g_op]
.ordinarymove:
    cmp eax, 0x8C
    jb .decode_move
    mov byte [g_width], 1
.decode_move:
    call g_decode
    mov eax, [g_op]
    cmp eax, 0x8D
    je .lea
    cmp eax, 0x8C
    je .getseg
    cmp eax, 0x8E
    je .putseg
    cmp eax, 0x8F
    je .poprm
    mov edi, [g_rm]
    mov esi, [g_src]
    cmp eax, 0x88
    jae .movreg
    cmp eax, 0x86
    jb .testreg
    call g_load
    push eax
    mov edi, esi
    call g_load
    mov edi, [g_rm]
    call g_store
    pop eax
    mov edi, [g_src]
    call g_store
    jmp .next
.testreg:
    call g_load
    push eax
    mov edi, esi
    call g_load
    pop edx
    mov ebp, 4
    call g_alu
    jmp .next
.movreg:
    test eax, 2
    jnz .movdir
    xchg esi, edi
.movdir:
    mov [g_dst], esi
    call g_load
    mov edi, [g_dst]
    call g_store
    jmp .next
.getseg:
    mov eax, [g_reg]
    cmp eax, 3
    ja g_bad
    movzx eax, word [G_ES+eax*2]
    mov edi, [g_rm]
    call g_store
    jmp .next
.putseg:
    mov ebx, [g_reg]
    cmp ebx, 3
    ja g_bad
    cmp ebx, 1
    je g_bad
    mov edi, [g_rm]
    mov ax, [edi]
    mov [G_ES+ebx*2], ax
    jmp .next
.lea:
    mov eax, [g_rm]
    cmp eax, COM_MEMORY
    jb g_bad
    mov eax, [g_tmp]
    mov edi, [g_src]
    mov [edi], ax
    jmp .next
.poprm:
    cmp dword [g_reg], 0
    jne g_bad
    call g_pop
    mov edi, [g_rm]
    call g_store
    jmp .next
.xchgax:
    mov byte [g_width], 1
    and eax, 7
    call g_regptr
    mov ax, [edi]
    xchg ax, [G_AX]
    mov [edi], ax
    jmp .next
.moffs:
    call g_word
    mov edx, [g_seg]
    cmp edx, -1
    jne .mseg
    mov edx, 3
.mseg:movzx edx, word [G_ES+edx*2]
    call g_address
    test byte [g_op], 2
    jnz .mstore
    call g_load
    mov edi, G_AX
    call g_store
    jmp .next
.mstore:
    push edi
    mov edi, G_AX
    call g_load
    pop edi
    call g_store
    jmp .next
.testax:
    call g_immediate
    mov edx, eax
    mov edi, G_AX
    call g_load
    mov ebp, 4
    call g_alu
    jmp .next
.jcc:
    and eax, 15
    mov ebp, eax
    shr ebp, 1
    movzx edx, word [G_FL]
    mov ecx, edx
    shr ecx, 7
    shr edx, 11
    xor edx, ecx
    and edx, 1
    movzx ebx, word [G_FL]
    shr ebx, 6
    and ebx, 1
    cmp ebp, 0
    je .jo
    cmp ebp, 1
    je .jc
    cmp ebp, 2
    je .jz
    cmp ebp, 3
    je .jbe
    cmp ebp, 4
    je .js
    cmp ebp, 5
    je .jp
    cmp ebp, 6
    je .jl
    or edx, ebx
    jmp .cond
.jo:movzx edx, word [G_FL]
    shr edx, 11
    jmp .mask
.jc:movzx edx, word [G_FL]
    jmp .mask
.jz:mov edx, ebx
    jmp .cond
.jbe:movzx edx, word [G_FL]
    or edx, ebx
    jmp .mask
.js:movzx edx, word [G_FL]
    shr edx, 7
    jmp .mask
.jp:movzx edx, word [G_FL]
    shr edx, 2
    jmp .mask
.jl:jmp .cond
.mask:and edx, 1
.cond:
    and eax, 1
    xor edx, eax
    push edx
    call g_fetch
    pop edx
    test edx, edx
    jz .next
    movsx eax, al
    add [G_IP], ax
    jmp .next
.string:
    cmp dword [g_rep], 0
    je .stringone
    cmp word [G_CX], 0
    je .next
    dec word [G_CX]
.stringone:
    mov al, [g_op]
    and al, 0xFE
    cmp al, 0xAA
    je .stringdest
    cmp al, 0xAE
    je .stringdest
    movzx eax, word [G_SI]
    mov edx, [g_seg]
    cmp edx, -1
    jne .stringsrc
    mov edx, 3
.stringsrc:
    movzx edx, word [G_ES+edx*2]
    call g_address
    mov [g_src], edi
    mov al, [g_op]
    and al, 0xFE
    cmp al, 0xAC
    je .stringoperate
.stringdest:
    movzx eax, word [G_DI]
    movzx edx, word [G_ES]
    call g_address
    mov [g_dst], edi
.stringoperate:
    movzx eax, byte [g_op]
    and eax, 0xFE
    cmp eax, 0xA4
    je .movs
    cmp eax, 0xAA
    je .stos
    cmp eax, 0xAC
    je .lods
    mov edi, [g_dst]
    call g_load
    mov edx, eax
    mov edi, [g_src]
    cmp byte [g_op], 0xAE
    jb .compare
    mov edi, G_AX
.compare:
    call g_load
    mov ebp, 7
    call g_alu
    jmp .stringadvance
.movs:mov edi, [g_src]
    call g_load
    mov edi, [g_dst]
    call g_store
    jmp .stringadvance
.stos:mov edi, G_AX
    call g_load
    mov edi, [g_dst]
    call g_store
    jmp .stringadvance
.lods:mov edi, [g_src]
    call g_load
    mov edi, G_AX
    call g_store
.stringadvance:
    movzx eax, byte [g_width]
    inc eax
    test word [G_FL], 0x400
    jz .positive
    neg eax
.positive:
    cmp byte [g_op], 0xAA
    jb .si
    cmp byte [g_op], 0xAC
    je .si
    cmp byte [g_op], 0xAD
    jne .di
.si:add [G_SI], ax
.di:
    cmp byte [g_op], 0xAC
    je .repeat
    cmp byte [g_op], 0xAD
    je .repeat
    add [G_DI], ax
.repeat:
    cmp dword [g_rep], 0
    je .next
    cmp word [G_CX], 0
    je .next
    mov al, [g_op]
    and al, 0xFE
    cmp al, 0xA6
    je .reptest
    cmp al, 0xAE
    jne .again
.reptest:
    test word [G_FL], 0x40
    setnz al
    cmp byte [g_rep], 0xF3
    sete bl
    cmp al, bl
    jne .next
.again:mov ax, [g_start]
    mov [G_IP], ax
    jmp .next
.special:
    cmp eax, 0xD0
    jb .before_shift
    cmp eax, 0xD3
    jbe .shift
.before_shift:
    cmp eax, 0x69
    je .imulimm
    cmp eax, 0x6B
    je .imulimm
    cmp eax, 0xC4
    je .farload
    cmp eax, 0xC5
    je .farload
    cmp eax, 0x60
    je .pushall
    cmp eax, 0x61
    je .popall
    cmp eax, 0xCF
    je .iret
    cmp eax, 0xC0
    je .shift
    cmp eax, 0xC1
    je .shift
    cmp eax, 0xE4
    jb .notport
    cmp eax, 0xE7
    jbe .port
    cmp eax, 0xEC
    jb .notport
    cmp eax, 0xEF
    jbe .port
.notport:
    cmp eax, 0xF6
    je .group3
    cmp eax, 0xF7
    je .group3
    cmp eax, 6
    je .pushseg
    cmp eax, 0x0E
    je .pushseg
    cmp eax, 0x16
    je .pushseg
    cmp eax, 0x1E
    je .pushseg
    cmp eax, 7
    je .popseg
    cmp eax, 0x17
    je .popseg
    cmp eax, 0x1F
    je .popseg
    cmp eax, 0x98
    je .cbw
    cmp eax, 0x99
    je .cwd
    cmp eax, 0x9C
    je .pushf
    cmp eax, 0x9D
    je .popf
    cmp eax, 0x9E
    je .sahf
    cmp eax, 0x9F
    je .lahf
    cmp eax, 0xC2
    je .retimm
    cmp eax, 0xC3
    je .ret
    cmp eax, 0xC6
    je .movrmimm
    cmp eax, 0xC7
    je .movrmimm
    cmp eax, 0xCC
    je g_bad
    cmp eax, 0xCD
    je .interrupt
    cmp eax, 0xE0
    jb .flagsop
    cmp eax, 0xE3
    jbe .loop
    cmp eax, 0xE8
    je .call
    cmp eax, 0xE9
    je .jump
    cmp eax, 0xEB
    je .shortjump
    cmp eax, 0xFE
    jae .group45
    jmp .flagsop
.imulimm:call comx_imul
    jmp .next
.farload:call comx_farload
    jmp .next
.pushall:call comx_pushall
    jmp .next
.popall:call comx_popall
    jmp .next
.iret:call comx_iret
    call comx_tick
    jmp .next
.port:call g_video_port
    jmp .next
.pushseg:shr eax, 3
    movzx eax, word [G_ES+eax*2]
    call g_push
    jmp .next
.popseg:shr eax, 3
    push eax
    call g_pop
    pop ebx
    mov [G_ES+ebx*2], ax
    jmp .next
.cbw:movsx ax, byte [G_AX]
    mov [G_AX], ax
    jmp .next
.cwd:mov ax, [G_AX]
    cwd
    mov [G_DX], dx
    jmp .next
.pushf:movzx eax, word [G_FL]
    call g_push
    jmp .next
.popf:call g_pop
    and ax, 0xCD5
    or ax, 2
    mov [G_FL], ax
    jmp .next
.sahf:mov al, [G_AX+1]
    and al, 0xD5
    or al, 2
    mov [G_FL], al
    jmp .next
.lahf:mov al, [G_FL]
    mov [G_AX+1], al
    jmp .next
.movrmimm:
    call g_decode
    cmp dword [g_reg], 0
    jne g_bad
    call g_immediate
    mov edi, [g_rm]
    call g_store
    jmp .next
.retimm:
    call g_word
    push eax
    call g_pop
    mov [G_IP], ax
    pop eax
    add [G_SP], ax
    jmp .next
.ret:call g_pop
    mov [G_IP], ax
    jmp .next
.call:
    call g_word
    mov [g_tmp], eax
    movzx eax, word [G_IP]
    call g_push
    mov eax, [g_tmp]
    jmp .addip
.jump:call g_word
    jmp .addip
.shortjump:call g_fetch
    movsx eax, al
.addip:add [G_IP], ax
    jmp .next
.loop:
    call g_fetch
    movsx eax, al
    cmp byte [g_op], 0xE3
    je .jcxz
    dec word [G_CX]
    jz .next
    cmp byte [g_op], 0xE2
    je .addip
    test word [G_FL], 0x40
    setnz dl
    mov bl, [g_op]
    and bl, 1
    cmp bl, dl
    je .addip
    jmp .next
.jcxz:cmp word [G_CX], 0
    je .addip
    jmp .next
.group45:
    call g_decode
    mov ebp, [g_reg]
    cmp ebp, 2
    jb .incdec
    cmp byte [g_op], 0xFF
    jne g_bad
    mov edi, [g_rm]
    call g_load
    cmp ebp, 6
    je .pushvalue
    cmp ebp, 4
    je .indirect
    cmp ebp, 2
    jne g_bad
    mov [g_tmp], eax
    movzx eax, word [G_IP]
    call g_push
    mov eax, [g_tmp]
.indirect:mov [G_IP], ax
    jmp .next
.pushvalue:call g_push
    jmp .next
.incdec:
    push word [G_FL]
    mov edi, [g_rm]
    mov [g_dst], edi
    call g_load
    imul ebp, 5
    mov edx, 1
    call g_alu
    mov edi, [g_dst]
    call g_store
    pop ax
    and ax, 1
    and word [G_FL], ~1
    or [G_FL], ax
    jmp .next
.flagsop:
    cmp eax, 0xFA
    je .cli
    cmp eax, 0xFB
    je .sti
    cmp eax, 0xF8
    je .clc
    cmp eax, 0xF9
    je .stc
    cmp eax, 0xF5
    je .cmc
    cmp eax, 0xFC
    je .cld
    cmp eax, 0xFD
    je .std
    jmp g_bad
.cli:and word [G_FL], ~0x200
    jmp .next
.sti:or word [G_FL], 0x200
    jmp .next
.clc:and word [G_FL], ~1
    jmp .next
.stc:or word [G_FL], 1
    jmp .next
.cmc:xor word [G_FL], 1
    jmp .next
.cld:and word [G_FL], ~0x400
    jmp .next
.std:or word [G_FL], 0x400
    jmp .next
.group3:
    call g_decode
    mov edi, [g_rm]
    call g_load
    mov ebp, [g_reg]
    cmp ebp, 0
    je .testimm
    cmp ebp, 2
    je .not
    cmp ebp, 3
    je .neg
    cmp ebp, 4
    je .mul
    cmp ebp, 5
    je .imul
    cmp ebp, 6
    je .div
    cmp ebp, 7
    je .idiv
    jmp g_bad
.testimm:
    push eax
    call g_immediate
    mov edx, eax
    pop eax
    mov ebp, 4
    call g_alu
    jmp .next
.not:
    not eax
    call g_store
    jmp .next
.neg:
    mov edx, eax
    xor eax, eax
    mov ebp, 5
    mov [g_dst], edi
    call g_alu
    mov edi, [g_dst]
    call g_store
    jmp .next
.mul:
    mov edx, eax
    movzx eax, byte [G_AX]
    cmp byte [g_width], 0
    je .mul8
    movzx eax, word [G_AX]
    imul eax, edx
    mov [G_AX], ax
    shr eax, 16
    mov [G_DX], ax
    jmp .mulflags
.mul8:
    imul eax, edx
    mov [G_AX], ax
    shr eax, 8
.mulflags:
    test eax, eax
    setnz al
    jmp .multiplyflags
.imul:
    movsx edx, al
    movsx eax, byte [G_AX]
    cmp byte [g_width], 0
    je .imul8
    mov edi, [g_rm]
    movsx edx, word [edi]
    movsx eax, word [G_AX]
    imul eax, edx
    mov [G_AX], ax
    mov edx, eax
    sar edx, 16
    mov [G_DX], dx
    movsx edx, ax
    cmp eax, edx
    setne al
    jmp .multiplyflags
.imul8:
    imul eax, edx
    mov [G_AX], ax
    movsx edx, al
    cmp eax, edx
    setne al
.multiplyflags:
    and word [G_FL], ~0x801
    movzx eax, al
    mov edx, eax
    shl edx, 11
    or eax, edx
    or [G_FL], ax
    jmp .next
.div:
    mov ecx, eax
    test ecx, ecx
    jz g_bad
    movzx eax, word [G_AX]
    xor edx, edx
    cmp byte [g_width], 0
    je .divide8
    movzx edx, word [G_DX]
    cmp edx, ecx
    jae g_bad
    shl edx, 16
    or eax, edx
    xor edx, edx
    div ecx
    mov [G_AX], ax
    mov [G_DX], dx
    jmp .next
.divide8:
    div ecx
    cmp eax, 255
    ja g_bad
    mov [G_AX], al
    mov [G_AX+1], dl
    jmp .next
.idiv:
    movsx ecx, al
    movsx eax, word [G_AX]
    cmp byte [g_width], 0
    je .signeddivide
    mov edi, [g_rm]
    movsx ecx, word [edi]
    movzx eax, word [G_AX]
    movzx edx, word [G_DX]
    shl edx, 16
    or eax, edx
.signeddivide:
    test ecx, ecx
    jz g_bad
    cmp eax, 0x80000000
    jne .safeidiv
    cmp ecx, -1
    je g_bad
.safeidiv:
    cdq
    idiv ecx
    cmp byte [g_width], 0
    je .signed8
    cmp eax, -32768
    jl g_bad
    cmp eax, 32767
    jg g_bad
    mov [G_AX], ax
    mov [G_DX], dx
    jmp .next
.signed8:
    cmp eax, -128
    jl g_bad
    cmp eax, 127
    jg g_bad
    mov [G_AX], al
    mov [G_AX+1], dl
    jmp .next
.shift:
    call g_decode
    mov edi, [g_rm]
    mov [g_dst], edi
    call g_load
    mov ecx, 1
    cmp byte [g_op], 0xC1
    ja .normalcount
    push eax
    call g_fetch
    mov ecx, eax
    pop eax
    jmp .shiftcount
.normalcount:
    test byte [g_op], 2
    jz .shiftcount
    movzx ecx, byte [G_CX]
.shiftcount:
    and ecx, 31
    jz .next
    mov ebp, [g_reg]
    cmp ebp, 6
    je g_bad
    ; Restore guest flags immediately before the host shift/rotate.
    movzx edx, word [G_FL]
    and edx, 0x8D5
    or edx, 0x202
    cmp byte [g_width], 0
    je .shiftbyte
    cmp ebp, 0
    je .rolw
    cmp ebp, 1
    je .rorw
    cmp ebp, 2
    je .rclw
    cmp ebp, 3
    je .rcrw
    cmp ebp, 4
    je .shlw
    cmp ebp, 5
    je .shrw
    push edx
    popfd
    sar ax, cl
    jmp .shiftflags
%macro G_SHIFT 2
.%1w:push edx
    popfd
    %2 ax, cl
    jmp .shiftflags
.%1b:push edx
    popfd
    %2 al, cl
    jmp .shiftflags
%endmacro
    G_SHIFT rol, rol
    G_SHIFT ror, ror
    G_SHIFT rcl, rcl
    G_SHIFT rcr, rcr
    G_SHIFT shl, shl
    G_SHIFT shr, shr
.shiftbyte:
    cmp ebp, 0
    je .rolb
    cmp ebp, 1
    je .rorb
    cmp ebp, 2
    je .rclb
    cmp ebp, 3
    je .rcrb
    cmp ebp, 4
    je .shlb
    cmp ebp, 5
    je .shrb
    push edx
    popfd
    sar al, cl
.shiftflags:
    pushfd
    pop edx
    and word [G_FL], ~0x8D5
    and edx, 0x8D5
    or [G_FL], dx
    mov edi, [g_dst]
    call g_store
    jmp .next
.interrupt:
    call g_fetch
    call g_interrupt
    jmp .next
.done:ret
g_slice_sp dd 0

; Text output is accumulated in an 80x25 screen; one host redraw per slice.
g_putch:
    pushad
    mov byte [g_changed], 1
    cmp al, 13
    je .cr
    cmp al, 10
    je .lf
    cmp al, 8
    je .bs
    cmp al, 9
    je .tab
    cmp al, 32
    jb .r
    mov edx, [g_row]
    imul edx, 80
    add edx, [g_col]
    mov [COM_SCREEN+edx], al
    inc dword [g_col]
    cmp dword [g_col], 80
    jb .r
    mov dword [g_col], 0
.lf:inc dword [g_row]
    cmp dword [g_row], 25
    jb .r
    mov dword [g_row], 24
    mov esi, COM_SCREEN+80
    mov edi, COM_SCREEN
    mov ecx, 1920
    rep movsb
    mov ecx, 80
    mov al, ' '
    rep stosb
    jmp .r
.cr:mov dword [g_col], 0
    jmp .r
.bs:cmp dword [g_col], 0
    je .r
    dec dword [g_col]
    jmp .r
.tab:mov eax, [g_col]
    or eax, 7
    inc eax
    cmp eax, 80
    jb .setcol
    xor eax, eax
.setcol:mov [g_col], eax
.r:popad
    ret

; Consume a queued DOS character or the first half of an extended pair.
g_take_key:
    mov ax, [g_key]
    mov word [g_key], 0
    test al, al
    jnz .r
    mov [g_key], ah
.r:ret

g_interrupt:
    cmp al, 0x20
    je c_finish
    cmp al, 0x21
    je .dos
    cmp al, 0x10
    je .video
    cmp al, 0x16
    je .bioskey
    jmp g_bad
.dos:
    cmp byte [G_AX+1], 0x25
    je comx_dos
    cmp byte [G_AX+1], 0x35
    je comx_dos
    cmp byte [G_AX+1], 0x2C
    je comx_dos
    mov al, [G_AX+1]
    cmp al, 0
    je c_finish
    cmp al, 0x4C
    je c_finish
    cmp al, 2
    je .char
    cmp al, 9
    je .dollar
    cmp al, 1
    je .keyecho
    cmp al, 7
    je .key
    cmp al, 8
    je .key
    cmp al, 0x0A
    je .line
    cmp al, 0x0B
    je .keystatus
    cmp al, 6
    je .direct
    cmp al, 0x30
    je .version
    cmp al, 0x40
    je .write
    cmp al, 0x19
    je .drive
    cmp al, 0x62
    je .psp
    ; Unsupported DOS services return DOS error 1, without host disk access.
    mov word [G_AX], 1
    or word [G_FL], 1
    ret
.char:mov al, [G_DX]
    call g_putch
    mov [G_AX], al
    ret
.dollar:
    movzx esi, word [G_DX]
    mov ebp, 65536
.dollarloop:
    dec ebp
    js g_bad
    mov eax, esi
    movzx edx, word [G_DS]
    mov byte [g_width], 0
    call g_address
    mov al, [edi]
    cmp al, '$'
    je .dollardone
    call g_putch
    inc esi
    cmp esi, 65536
    jb .dollarloop
    jmp g_bad
.dollardone:mov byte [G_AX], '$'
    ret
.write:
    cmp word [G_BX], 1
    je .writeok
    cmp word [G_BX], 2
    jne .writebad
.writeok:
    movzx esi, word [G_DX]
    movzx ebp, word [G_CX]
.writeloop:
    test ebp, ebp
    jz .writedone
    mov eax, esi
    movzx edx, word [G_DS]
    mov byte [g_width], 0
    call g_address
    mov al, [edi]
    call g_putch
    inc esi
    dec ebp
    cmp esi, 65536
    jbe .writeloop
    jmp g_bad
.writedone:
    mov ax, [G_CX]
    mov [G_AX], ax
    and word [G_FL], ~1
    ret
.writebad:mov word [G_AX], 6
    or word [G_FL], 1
    ret
.version:mov word [G_AX], 0x0005
    mov word [G_BX], 0
    ret
.drive:mov byte [G_AX], 2
    ret
.psp:mov word [G_BX], 0x1000
    ret
.direct:cmp byte [G_DX], 0xFF
    jne .char
    cmp word [g_key], 0
    je .nokey
    mov al, [g_key]
    mov [G_AX], al
    mov word [g_key], 0
    and word [G_FL], ~0x40
    ret
.nokey:mov byte [G_AX], 0
    or word [G_FL], 0x40
    ret
.keystatus:
    cmp word [g_key], 0
    setne al
    neg al
    mov [G_AX], al
    ret
.keyecho:
    cmp word [g_key], 0
    je .echowait
    call g_take_key
    mov [G_AX], al
    jmp g_putch
.echowait:mov byte [g_wait], 1
    ret
.key:
    cmp word [g_key], 0
    je .keywait
    call g_take_key
    mov [G_AX], al
    ret
.keywait:mov byte [g_wait], 2
    ret
.line:
    movzx eax, word [G_DX]
    movzx edx, word [G_DS]
    mov byte [g_width], 1
    call g_address
    movzx eax, byte [edi]
    add eax, edi
    add eax, 2
    cmp eax, COM_MEMORY+65536
    jae g_bad
    mov [c_line], edi
    mov byte [edi+1], 0
    mov byte [g_wait], 4
    ret
.bioskey:
    cmp byte [G_AX+1], 0
    je .bioswait
    cmp byte [G_AX+1], 0x10
    je .bioswait
    cmp byte [G_AX+1], 1
    je .biosstatus
    cmp byte [G_AX+1], 0x11
    jne g_bad
.biosstatus:
    cmp word [g_key], 0
    je .biosnone
    mov ax, [g_key]
    mov [G_AX], ax
    and word [G_FL], ~0x40
    ret
.biosnone:or word [G_FL], 0x40
    ret
.bioswait:
    cmp word [g_key], 0
    je .bioswaiting
    mov ax, [g_key]
    mov [G_AX], ax
    mov word [g_key], 0
    ret
.bioswaiting:mov byte [g_wait], 3
    ret
.video:
    cmp byte [G_AX+1], 0x10
    je g_video_palette
    cmp byte [g_video], 0x13
    jne .textvideo
    cmp byte [G_AX+1], 0x0C
    je g_video_pixel
    cmp byte [G_AX+1], 0x0D
    je g_video_pixel
    cmp byte [G_AX+1], 0x0E
    je g_bad
.textvideo:
    mov al, [G_AX+1]
    cmp al, 0x0E
    je .teletype
    cmp al, 0x0F
    je .mode
    cmp al, 0
    je .setmode
    cmp al, 2
    je .cursor
    cmp al, 3
    je .getcursor
    cmp al, 1
    je .ignore
    jmp g_bad
.teletype:mov al, [G_AX]
    jmp g_putch
.mode:mov word [G_AX], 0x5003
    cmp byte [g_video], 0x13
    jne .modepage
    mov word [G_AX], 0x2813
.modepage:
    mov byte [G_BX+1], 0
    ret
.setmode:
    mov al, [G_AX]
    and al, 0x7F
    cmp al, 0x13
    je g_video_mode13
    cmp al, 3
    jne g_bad
    mov byte [g_video], 3
    mov byte [c_drag], 0
    mov edi, COM_SCREEN
    mov al, ' '
    mov ecx, 2000
    rep stosb
    mov dword [g_col], 0
    mov dword [g_row], 0
    mov byte [g_changed], 1
    ret
.cursor:
    movzx eax, byte [G_DX]
    cmp eax, 80
    jae g_bad
    mov [g_col], eax
    movzx eax, byte [G_DX+1]
    cmp eax, 25
    jae g_bad
    mov [g_row], eax
    ret
.getcursor:
    mov eax, [g_col]
    mov [G_DX], al
    mov eax, [g_row]
    mov [G_DX+1], al
    mov word [G_CX], 0x0607
.ignore:ret
