; Assemble a slice of the same dictionary into existing module padding.
; RU_FIRST/RU_COUNT are storage contracts; kernel reconstructs the byte stream.
%assign RU_POS 0
%macro RU_DB 1-*
    %rep %0
        %if RU_POS >= RU_FIRST && RU_POS < RU_FIRST + RU_COUNT
            db %1
        %endif
        %assign RU_POS RU_POS + 1
        %rotate 1
    %endrep
%endmacro
%include "src/desktop/ru_dict.inc"
%if RU_POS > 11200
    %error "Russian dictionary exceeds its fixed module storage"
%endif
%if RU_FIRST + RU_COUNT > RU_POS
    times RU_FIRST + RU_COUNT - RU_POS db 0
%endif
%unmacro RU_DB 1-*
