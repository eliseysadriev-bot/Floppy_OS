; Shared RGB retained surfaces. The linear driver lives in reserved module padding.
RENDER_CANVAS equ VID_CANVAS
RENDER_FRONT equ VID_FRONT
RENDER_DESKTOP equ VID_DESKTOP
RENDER_LEFT equ VID_DIRTY
RENDER_RIGHT equ VID_DIRTY+VID_MAX_H*4
RENDER_MIN_KB equ 95*1024
frame_available:
    cmp byte [render_ready],0
    je .no
    stc
    ret
.no:clc
    ret
render_init:
    pushad
    mov esi,render_video_context
    call VID_INIT
    setc byte [render_ready]
    popad
    ret
render_reset:
    cmp byte [render_ready],0
    je .done
    mov dword [aw_valid],0
    jmp VID_RESET
.done:ret
render_mark:
    jmp VID_MARK
render_rect:
    jmp VID_RECT
frame_copy:
    cmp byte [render_ready],0
    je .fallback
    jmp VID_COPY
.fallback:clc
    ret
render_flush:
    cmp byte [render_ready],0
    je .done
    jmp VID_FLUSH
.done:ret
render_big:
    jmp VID_GLYPH
render_video_context:
    dd render_ready,frame_depth,aw_ctx,render_desktop_valid
    dd cu_on,cu_kind,cu_scale,cu_info,cursor_show,cursor_hide,com_badge,cp_col
render_desktop_valid db 0
render_ready db 0
