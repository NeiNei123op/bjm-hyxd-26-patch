    .text
    .globl patch_entry
patch_entry:
    stp x29, x30, [sp, #-0x20]!
    mov x29, sp
    mov w8, #1
    str w8, [x1]
    str wzr, [x1, #4]
    str w8, [x1, #8]
    str wzr, [x1, #12]
    str w8, [x1, #16]
    ldp x29, x30, [sp], #0x20
    ret
