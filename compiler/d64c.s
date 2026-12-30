.global _start
.equ CODE_OFF, 120
.equ DATA_OFF, 2168

.section .text
_start:
    mov x29, sp
    // w28 flags: bit 0 = alleen compileren (-c), bit 1 = ook runnen (-r)
    mov w28, #0
    ldr x9, [sp]                // argc
    cmp x9, #2
    b.lt err
    add x8, sp, #16             // argv[1]
arg_loop:
    subs x9, x9, #1
    b.le err
    ldr x1, [x8], #8
    ldrb w2, [x1]
    cmp w2, #'-'
    b.ne arg_done
    ldrb w2, [x1, #1]
    ldrb w3, [x1, #2]
    cbnz w3, arg_done
    cmp w2, #'c'
    b.eq set_c
    cmp w2, #'r'
    b.eq set_r
    b arg_done
set_c:
    orr w28, w28, #1
    b arg_loop
set_r:
    orr w28, w28, #2
    b arg_loop
arg_done:
    // Zonder vlaggen (w28 == 0): compileer + run + auto-opruiming
    cbnz w28, open_in
    mov w28, #6                 // bit 1 (run) | bit 2 (unlink temp)
open_in:
    mov x0, #-100
    mov x2, #0
    mov x3, #0
    mov x8, #56                 // openat
    svc #0
    cmp x0, #0
    b.lt err
    mov x19, x0
    adrp x1, src
    add x1, x1, :lo12:src
    mov x2, #16384
    mov x8, #63                 // read
    svc #0
    cmp x0, #0
    b.lt err
    mov x20, x0
    mov x0, x19
    mov x8, #57                 // close
    svc #0

    adrp x10, elf
    add x10, x10, :lo12:elf
    mov x11, #CODE_OFF          // code cursor
    mov x12, #DATA_OFF          // data cursor
    mov w13, #0                 // open say-batch lengte
    mov x14, #0                 // start offset van open say-batch
    mov w15, #0                 // laatste peephole-tag (1=sync, 2=pause)
    mov w16, #0                 // skip-diepte (voor repeat 0)
    mov w17, #0                 // actieve lus (1=ja, 0=unrolled)
    mov w21, #0                 // exitcode
    mov w22, #0                 // 1 als mem gebruikt is
    mov x23, #CODE_OFF          // loop start
    adrp x24, src
    add x24, x24, :lo12:src
    add x25, x24, x20

loop_ln:
    cmp x24, x25
    b.ge finish
ws:
    cmp x24, x25
    b.ge finish
    ldrb w0, [x24]
    cmp w0, #' '
    b.eq ws_n
    cmp w0, #'\t'
    b.eq ws_n
    cmp w0, #'\r'
    b.eq ws_n
    cmp w0, #'\n'
    b.eq ws_n
    b got_ln
ws_n:
    add x24, x24, #1
    b ws

got_ln:
    adrp x0,lno; add x0,x0,:lo12:lno; ldr w1,[x0]; add w1,w1,1; str w1,[x0]; mov x26,x24
eol:
    cmp x24, x25
    b.ge eol_ok
    ldrb w0, [x24]
    cmp w0, #'\n'
    b.eq eol_ok
    cmp w0, #'\r'
    b.eq eol_ok
    add x24, x24, #1
    b eol
eol_ok:
    mov x27, x24
    cmp x24, x25
    b.ge trim_end
    add x24, x24, #1
trim_end:
    cmp x27, x26
    b.le parse
    sub x0, x27, #1
    ldrb w0, [x0]
    cmp w0, #' '
    b.eq trim_dec
    cmp w0, #'\t'
    b.eq trim_dec
    cmp w0, #':'
    b.eq trim_dec
    cmp w0, #')'
    b.eq trim_dec
    b parse
trim_dec:
    sub x27, x27, #1
    b trim_end

parse:
    sub x1, x27, x26
    cmp x1, #2
    b.lt loop_ln
    ldrb w0, [x26]
    cmp w0, #'/'
    b.ne chk_skip
    ldrb w2, [x26, #1]
    cmp w2, #'/'
    b.eq loop_ln

chk_skip:
    cmp x1, #4
    b.ne chk_sk2
    cmp w0, #'e'
    b.ne chk_sk2
    ldrb w2, [x26, #1]
    cmp w2, #'l'
    b.ne chk_sk2
    eor w16, w16, #1
    b loop_ln
chk_sk2:
    cbz w16, chk_w
    cmp w0,'e'; b.eq sk_d; cmp w0,'d'; b.ne loop_ln
sk_d: sub w16,w16,1; b loop_ln
chk_w:
    cmp w0,'e'; b.ne cw2; cmp x1,3; b.eq loop_ln
cw2:
    cmp w0,'w'; b.ne chk_say; cmp x1,6; b.lt chk_say
    bl eval_when; cbnz w0,loop_ln; mov w16,1; b loop_ln
    cmp w0, #'d'
    b.ne loop_ln
    ldrb w2, [x26, #1]
    cmp w2, #'o'
    b.ne loop_ln
    ldrb w2, [x26, #2]
    cmp w2, #'n'
    b.ne loop_ln
    ldrb w2, [x26, #3]
    cmp w2, #'e'
    b.ne loop_ln
    sub w16, w16, #1
    b loop_ln

chk_say:
    cmp x1, #4
    b.lt not_say
    cmp w0, #'s'
    b.ne not_say
    ldrb w2, [x26, #1]
    cmp w2, #'a'
    b.ne not_say
    ldrb w2, [x26, #2]
    cmp w2, #'y'
    b.ne not_say
    ldrb w2, [x26, #3]
    cmp w2, #' '
    b.eq say_ok
    cmp w2, #'('
    b.ne not_say
say_ok:
    cbnz w13, say_app
    mov x14, x12
say_app:
    add x2, x26, #4
    cmp x2, x27
    b.ge say_nl
    ldrb w3, [x2]
    cmp w3, #'"'
    b.eq sq_ok
    bl emit_var; cbnz w0, say_nl; b say_cp
sq_ok:
    add x2, x2, #1
    cmp x27, x2
    b.le say_nl
    sub x3, x27, #1
    ldrb w3, [x3]
    cmp w3, #'"'
    b.ne say_cp
    sub x27, x27, #1
say_cp:
    cmp x2, x27
    b.ge say_nl
    ldrb w3, [x2], #1
    strb w3, [x10, x12]
    add x12, x12, #1
    add w13, w13, #1
    b say_cp
say_nl:
    mov w3, #'\n'
    strb w3, [x10, x12]
    add x12, x12, #1
    add w13, w13, #1
    mov w15, #0
    b loop_ln

not_say:
    bl flush_say
    bl try_var
    cbnz w0, loop_ln
    ldrb w0, [x26]
    cmp w0, #'i'
    b.eq do_imp
    cmp w0, #'r'
    b.eq chk_ren
    cmp w0, #'v'
    b.eq do_vid
    cmp w0, #'m'
    b.eq do_mem
    cmp w0, #'p'
    b.eq do_pause
    cmp w0, #'r'
    b.eq do_rep
    cmp w0, #'d'
    b.eq do_done
    cmp w0, #'s'
    b.ne loop_ln
    ldrb w2, [x26, #1]
    cmp w2, #'y'
    b.eq do_sync
    cmp w2,'t'; b.eq do_stop; b die_line

do_imp:
    cbnz w22, loop_ln
    b do_mem
chk_ren:
    ldrb w9, [x26, #2]
    cmp w9, #'n'
    b.ne do_rep
    adrp x2, ppm_hdr
    add x2, x2, :lo12:ppm_hdr
    mov x14, x12
    mov w4, #13
pr_h:
    ldrb w5, [x2], #1
    strb w5, [x10, x12]
    add x12, x12, #1
    subs w4, w4, #1
    b.ne pr_h
    mov w13, #13
    bl flush_say
    // vul 64x64x3 = 12288 RGB-bytes in mmap-buffer [x19] en schrijf naar fd 1
    ldr w0, =0xd2860015
    bl emit32
    ldr w0, =0xaa1303f5
    bl emit32
    ldr w0, =0x53021ea9
    bl emit32
    ldr w0, =0x380016a9
    bl emit32
    ldr w0, =0xf10006b5
    bl emit32
    ldr w0, =0x54ffffa1
    bl emit32
    ldr w0, =0xd2800020
    bl emit32
    ldr w0, =0xaa1303e1
    bl emit32
    ldr w0, =0xd2860002
    bl emit32
    ldr w0, =0xd2800808
    bl emit32
    ldr w0, =0xd4000001
    bl emit32
    b loop_ln
do_vid:
    ldrb w9, [x26, #1]
    cmp w9, #'f'
    b.eq vid_flip
    cmp w9, #'k'
    b.eq vid_vk
    adrp x2, sv_c
    add x2, x2, :lo12:sv_c
    mov w3, #7
    cmp w9, #'c'
    b.eq vid_wr
    adrp x2, sv_2
    add x2, x2, :lo12:sv_2
    mov w3, #39
    cmp w9, #'2'
    b.eq vid_wr
    ldrb w8, [x26, #4]
    adrp x2, sv_pyr
    add x2, x2, :lo12:sv_pyr
    mov w3, #42
    cmp w8, #'p'
    b.eq vid_wr
    adrp x2, sv_sph
    add x2, x2, :lo12:sv_sph
    mov w3, #42
    cmp w8, #'s'
    b.eq vid_wr
    adrp x2, sv_3
    add x2, x2, :lo12:sv_3
    mov w3, #48
vid_wr:
    mov x14, x12
    mov w4, w3
vw_cp:
    ldrb w5, [x2], #1
    strb w5, [x10, x12]
    add x12, x12, #1
    subs w4, w4, #1
    b.ne vw_cp
    mov w13, w3
    bl flush_say
    b loop_ln
vid_vk:
    adrp x2, vk_path
    add x2, x2, :lo12:vk_path
    mov x14, x12
    mov w4, #25
vk_cp:
    ldrb w5, [x2], #1
    strb w5, [x10, x12]
    add x12, x12, #1
    subs w4, w4, #1
    b.ne vk_cp
    ldr w0, =0x92800c60
    bl emit32
    sub x5, x14, x11
    and w6, w5, #3
    lsl w6, w6, #29
    lsr x7, x5, #2
    ldr w8, =0x7ffff
    and w7, w7, w8
    lsl w7, w7, #5
    orr w0, w6, w7
    ldr w8, =0x10000001
    orr w0, w0, w8
    bl emit32
    ldr w0, =0xd2800002
    bl emit32
    ldr w0, =0xd2800608
    bl emit32
    ldr w0, =0xd4000001
    bl emit32
    adrp x2, sv_vk
    add x2, x2, :lo12:sv_vk
    mov w3, #30
    b vid_wr
vid_flip:
    mov x14, x12
    str xzr, [x10, x12]
    add x12, x12, #8
    ldr x3, =33333333
    str x3, [x10, x12]
    add x12, x12, #8
    sub x5, x14, x11
    and w6, w5, #3
    lsl w6, w6, #29
    lsr x7, x5, #2
    ldr w8, =0x7ffff
    and w7, w7, w8
    lsl w7, w7, #5
    orr w0, w6, w7
    ldr w8, =0x10000000
    orr w0, w0, w8
    bl emit32
    ldr w0, =0xd2800001
    bl emit32
    ldr w0, =0xd2800ca8
    bl emit32
    ldr w0, =0xd4000001
    bl emit32
    b loop_ln
do_mem:
    mov w15, #0
    mov w22, #1
    ldr w0, =0xd2800000         // mov x0, #0
    bl emit32
    ldr w0, =0xd2a00021         // mov x1, #65536
    bl emit32
    ldr w0, =0xd2800062         // mov x2, #3 (RW)
    bl emit32
    ldr w0, =0xd2800443         // mov x3, #0x22 (PRIV|ANON)
    bl emit32
    ldr w0, =0x92800004         // mov x4, #-1
    bl emit32
    ldr w0, =0xd2800005         // mov x5, #0
    bl emit32
    ldr w0, =0xd2801bc8         // mov x8, #222 (mmap)
    bl emit32
    ldr w0, =0xd4000001         // svc #0
    bl emit32
    ldr w0, =0xaa0003f3         // mov x19, x0
    bl emit32
    ldr w0, =0xf9800260         // prfm pldl1keep, [x19]
    bl emit32
    b loop_ln

do_sync:
    cmp w15, #1
    b.eq loop_ln                // peephole: dubbele sync weg
    mov w15, #1
    ldr w0, =0xd5033f9f         // dsb sy
    bl emit32
    b loop_ln

do_pause:
    cmp w15, #2
    b.eq loop_ln                // peephole: dubbele pause weg
    mov w15, #2
    ldr w0, =0xd503203f         // yield
    bl emit32
    b loop_ln

do_rep:
    mov w15, #0
    add x2, x26, #7
    bl parse_val
    cbz w3, rep_zero            // dead-code skip
    cmp w3, #1
    b.eq rep_one                // unroll
    lsl w0, w3, #5
    ldr w4, =0xd2800014         // movz x20, #N
    orr w0, w0, w4
    bl emit32
    mov x23, x11
    mov w17, #1
    b loop_ln
rep_zero:
    mov w16, #1
    b loop_ln
rep_one:
    mov w17, #0
    b loop_ln

do_done:
    cmp x1, #4
    b.ne die_line
    mov w15, #0
    cbz w17, loop_ln
    mov w17, #0
    ldr w0, =0xf1000694         // subs x20, x20, #1
    bl emit32
    sub x2, x23, x11
    asr x2, x2, #2
    ldr w3, =0x7ffff
    and w2, w2, w3
    lsl w0, w2, #5
    ldr w3, =0x54000001         // b.ne x23
    orr w0, w0, w3
    bl emit32
    b loop_ln

do_stop:
    add x2, x26, #5
    bl parse_val
    and w21, w3, #0xff
    b loop_ln

finish:
    cmp sp, x29
    b.eq real_fin
    ret
real_fin:
    bl flush_say
    cbz w22, fin_exit
    ldr w0, =0xaa1303e0         // mov x0, x19
    bl emit32
    ldr w0, =0xd2a00021         // mov x1, #65536
    bl emit32
    ldr w0, =0xd2801ae8         // mov x8, #215 (munmap)
    bl emit32
    ldr w0, =0xd4000001         // svc #0
    bl emit32
fin_exit:
    ldr w0, =0xd5033f9f         // dsb sy
    bl emit32
    lsl w0, w21, #5
    ldr w2, =0xd2800000         // movz x0, #exitcode
    orr w0, w0, w2
    bl emit32
    ldr w0, =0xd2800ba8         // movz x8, #93 (exit)
    bl emit32
    ldr w0, =0xd4000001         // svc #0
    bl emit32

    str x12, [x10, #96]         // p_filesz
    str x12, [x10, #104]        // p_memsz
    mov x0, #-100
    adrp x1, out_fn
    add x1, x1, :lo12:out_fn
    tbz w28, #2, use_out_fn
    adrp x1, tmp_fn
    add x1, x1, :lo12:tmp_fn
use_out_fn:
    mov x2, #577
    mov x3, #493
    mov x8, #56                 // openat
    svc #0
    cmp x0, #0
    b.lt err
    mov x19, x0
    mov x1, x10
    mov x2, x12
    mov x8, #64                 // write
    svc #0
    mov x0, x19
    mov x8, #57                 // close
    svc #0
    tbz w28, #1, done_exit
    adrp x2, out_fn
    add x2, x2, :lo12:out_fn
    tbz w28, #2, exec_bin
    adrp x2, tmp_fn
    add x2, x2, :lo12:tmp_fn
exec_bin:
    // Open binary als fd (O_RDONLY) zodat unlinkat vóór execve veilig kan opruimen
    mov x0, #-100
    mov x1, x2
    mov x2, #0
    mov x3, #0
    mov x8, #56                 // openat
    svc #0
    cmp x0, #0
    b.lt err
    mov x19, x0
    tbz w28, #2, do_execveat
    mov x0, #-100
    adrp x1, tmp_fn
    add x1, x1, :lo12:tmp_fn
    mov x2, #0
    mov x8, #35                 // unlinkat (.d64_tmp direct weg van schijf)
    svc #0
do_execveat:
    // execveat(fd, "", argv_empty, envp_empty, AT_EMPTY_PATH=0x1000) -> syscall 281
    mov x0, x19
    adrp x1, empty_s
    add x1, x1, :lo12:empty_s
    adrp x2, empty_arr
    add x2, x2, :lo12:empty_arr
    mov x3, x2
    mov x4, #0x1000
    mov x8, #281
    svc #0
    b err
done_exit:
    mov x0, #0
    mov x8, #93
    svc #0

err:
    mov x0, #1
    mov x8, #93
    svc #0


// Leest een getal of bestaande variabelenaam vanaf x2..x27 -> w3
parse_val:
    stp x30, x4, [sp, #-16]!
pv_ws:
    cmp x2, x27
    b.ge pv_zero
    ldrb w4, [x2]
    cmp w4, #' '
    b.eq pv_sp
    cmp w4, #'('
    b.eq pv_sp
    cmp w4, #'\t'
    b.ne pv_chk
pv_sp:
    add x2, x2, #1
    b pv_ws
pv_chk:
    sub w5, w4, #'0'
    cmp w5, #9
    b.hi pv_var
    bl parse_u16
    b pv_ret
pv_var:
    mov x4, x2
pv_vend:
    cmp x2, x27
    b.ge pv_vfind
    ldrb w5, [x2]
    cmp w5, #' '
    b.eq pv_vfind
    cmp w5, #')'
    b.eq pv_vfind
    cmp w5, #':'
    b.eq pv_vfind
    cmp w5, #'\t'
    b.eq pv_vfind
    add x2, x2, #1
    b pv_vend
pv_vfind:
    sub x5, x2, x4
    ldrb w6, [x4]
    cmp x5, #4
    b.ne pv_chk_f
    cmp w6, #'T'
    b.eq pv_is_t
    cmp w6, #'t'
    b.ne pv_lookup
pv_is_t:
    mov w3, #1
    b pv_ret
pv_chk_f:
    cmp x5, #5
    b.ne pv_lookup
    cmp w6, #'F'
    b.eq pv_zero
    cmp w6, #'f'
    b.eq pv_zero
pv_lookup:              // naam lengte
    mov w6, #0                  // create = 0
    bl find_var
    cbz x0, pv_zero
    ldrh w3, [x0, #16]
    b pv_ret
pv_zero:
    mov w3, #0
pv_ret:
    ldp x30, x4, [sp], #16
    ret

// Zoekt of maakt variabele (x4 = naam, x5 = len, w6 = create) -> x0 = slot (24 bytes)
// Dynamische variabeletabel via SYS_MMAP (222), 64 KB per pagina (2700 slots/pagina, geen vaste limiet)
alloc_var_page:
    stp x1, x2, [sp, #-16]!
    stp x3, x4, [sp, #-16]!
    stp x5, x8, [sp, #-16]!
    mov x0, #0
    mov x1, #65536
    mov x2, #3
    mov x3, #0x22
    mov x4, #-1
    mov x5, #0
    mov x8, #222
    svc #0
    cmp x0, #0
    b.lt avp_fail
    str xzr, [x0, #0]           // next = NULL
    str xzr, [x0, #8]           // count = 0
    b avp_ret
avp_fail:
    mov x0, #0
avp_ret:
    ldp x5, x8, [sp], #16
    ldp x3, x4, [sp], #16
    ldp x1, x2, [sp], #16
    ret

find_var:
    stp x7, x8, [sp, #-16]!
    stp x13, x15, [sp, #-16]!
    stp x17, x30, [sp, #-16]!
    adrp x17, var_head
    add x17, x17, :lo12:var_head
    ldr x7, [x17]
    cbnz x7, fv_page
    bl alloc_var_page
    cbz x0, fv_none
    str x0, [x17]
    mov x7, x0
fv_page:
    mov x17, x7                 // huidige pagina
    ldr x8, [x17, #8]           // aantal bezette slots in deze pagina
    add x7, x17, #16            // eerste slot
fv_lp:
    cbz x8, fv_next_page
    ldrb w9, [x7, #19]
    cmp x9, x5
    b.ne fv_step
    mov x15, #0
fv_cmp:
    cmp x15, x5
    b.ge fv_hit
    ldrb w9, [x7, x15]
    ldrb w13, [x4, x15]
    cmp w9, w13
    b.ne fv_step
    add x15, x15, #1
    b fv_cmp
fv_step:
    add x7, x7, #24
    sub x8, x8, #1
    b fv_lp
fv_next_page:
    ldr x0, [x17, #0]
    cbz x0, fv_maybe_new
    mov x7, x0
    b fv_page
fv_maybe_new:
    cbz w6, fv_none
    ldr x8, [x17, #8]
    cmp x8, #2700
    b.lt fv_alloc_slot
    bl alloc_var_page
    cbz x0, fv_none
    str x0, [x17, #0]           // koppel nieuwe 64 KB pagina aan keten
    mov x17, x0
    mov x8, #0
fv_alloc_slot:
    mov x9, #24
    mul x9, x8, x9
    add x7, x17, #16
    add x7, x7, x9
    add x8, x8, #1
    str x8, [x17, #8]
    mov w9, #1
    strb w9, [x7, #18]
    cmp x5, #16
    b.le fv_l_ok
    mov x5, #16
fv_l_ok:
    strb w5, [x7, #19]
    mov x15, #0
fv_cp:
    cmp x15, x5
    b.ge fv_hit
    ldrb w9, [x4, x15]
    strb w9, [x7, x15]
    add x15, x15, #1
    b fv_cp
fv_hit:
    mov x0, x7
    b fv_out
fv_none:
    mov x0, #0
fv_out:
    ldp x17, x30, [sp], #16
    ldp x13, x15, [sp], #16
    ldp x7, x8, [sp], #16
    ret

try_var:
    stp x30, x19, [sp, #-16]!
    stp x13, x14, [sp, #-16]!
    stp x15, x16, [sp, #-16]!
    mov x2, x26
tv_id:
    cmp x2, x27
    b.ge tv_no
    ldrb w3, [x2]
    cmp w3, #' '
    b.eq tv_id_end
    cmp w3, #'='
    b.eq tv_id_end
    cmp w3, #'+'
    b.eq tv_id_end
    cmp w3, #'-'
    b.eq tv_id_end
    add x2, x2, #1
    b tv_id
tv_id_end:
    sub x5, x2, x26
    cbz x5, tv_no
tv_sp:
    cmp x2, x27
    b.ge tv_no
    ldrb w3, [x2]
    cmp w3, #' '
    b.ne tv_op
    add x2, x2, #1
    b tv_sp
tv_op:
    mov w19, #0                 // 0 = set, 1 = add, 2 = sub
    cmp w3, #'='
    b.eq tv_eq
    cmp w3, #'+'
    b.eq tv_plus
    cmp w3, #'-'
    b.eq tv_minus
    b tv_no
tv_plus:
    add x2, x2, #1
    cmp x2, x27
    b.ge tv_no
    ldrb w3, [x2]
    cmp w3, #'='
    b.ne tv_no
    mov w19, #1
    b tv_eq
tv_minus:
    add x2, x2, #1
    cmp x2, x27
    b.ge tv_no
    ldrb w3, [x2]
    cmp w3, #'='
    b.ne tv_no
    mov w19, #2
tv_eq:
    add x2,x2,1; mov x4,x26; mov w6,1; bl find_var; cbz x0,tv_no; mov x16,x0
tws: cmp x2,x27; b.ge tn; ldrb w3,[x2]; cmp w3,' '; b.ne tr; add x2,x2,1; b tws
tr: cmp w3,'"'; b.eq tstr; cmp w3,'p'; b.ne tn
    bl put_pack; mov w0,1; b tv_out
tstr: bl put_str; mov w0,1; b tv_out
tn: strb wzr,[x16,20]                 // slot
    bl parse_val                // w3 = rechterwaarde
    ldrh w4, [x16, #16]
    cmp w19, #1
    b.eq tv_do_add
    cmp w19, #2
    b.eq tv_do_sub
    mov w4, w3
    b tv_store
tv_do_add:
    add w4, w4, w3
    b tv_store
tv_do_sub:
    sub w4, w4, w3
tv_store:
    and w4, w4, #0xffff
    strh w4, [x16, #16]
    mov w0, #1
    b tv_out
tv_no:
    mov w0, #0
tv_out:
    ldp x15, x16, [sp], #16
    ldp x13, x14, [sp], #16
    ldp x30, x19, [sp], #16
    ret

put_str:
    stp x30,x7,[sp,-16]!; add x2,x2,1; adrp x7,sp_b; add x7,x7,:lo12:sp_b
    adrp x8,sp_i; add x8,x8,:lo12:sp_i; ldr w9,[x8]; strh w9,[x16,16]
ps1: cmp x2,x27; b.ge ps2; ldrb w3,[x2],1; cmp w3,'"'; b.eq ps2
    strb w3,[x7,x9]; add w9,w9,1; b ps1
ps2: ldrh w3,[x16,16]; sub w3,w9,w3; strb w3,[x16,21]; mov w3,1; strb w3,[x16,20]
    str w9,[x8]; ldp x30,x7,[sp],16; ret
put_pack:
    stp x30,x19,[sp,-16]!; stp x20,x21,[sp,-16]!; add x2,x2,5
    adrp x19,sp_b; add x19,x19,:lo12:sp_b; adrp x20,sp_i; add x20,x20,:lo12:sp_i
    ldr w21,[x20]; strh w21,[x16,16]; mov w8,0
pk0: cmp x2,x27; b.ge pk9; ldrb w3,[x2]
    cmp w3,' '; b.eq pka; cmp w3,','; b.eq pka; cmp w3,')'; b.eq pk9; b pkg
pka: add x2,x2,1; b pk0
pkg: cbz w8,pkn; mov w3,','; strb w3,[x19,x21]; add w21,w21,1
    mov w3,' '; strb w3,[x19,x21]; add w21,w21,1
pkn: add w8,w8,1; mov x4,x2
pkt: cmp x2,x27; b.ge pke; ldrb w3,[x2]
    cmp w3,','; b.eq pke; cmp w3,')'; b.eq pke; cmp w3,' '; b.eq pke; add x2,x2,1; b pkt
pke: sub x5,x2,x4; mov w6,0; bl find_var; cbz x0,pk0
    ldrb w3,[x0,20]; cbz w3,pknum; ldrh w4,[x0,16]; ldrb w5,[x0,21]
pkc: cbz w5,pk0; ldrb w3,[x19,x4]; strb w3,[x19,x21]; add w4,w4,1; add w21,w21,1; sub w5,w5,1; b pkc
pknum: ldrh w0,[x0,16]; add x1,x19,x21; bl u16s; add w21,w21,w0; b pk0
pk9: ldrh w3,[x16,16]; sub w3,w21,w3; strb w3,[x16,21]; mov w3,1; strb w3,[x16,20]
    str w21,[x20]; ldp x20,x21,[sp],16; ldp x30,x19,[sp],16; ret
u16s:
    stp x2,x3,[sp,-16]!; stp x4,x5,[sp,-16]!; sub sp,sp,16; mov x2,sp; mov w3,10; mov w4,0
u1: cbz w0,u2; udiv w5,w0,w3; msub w6,w5,w3,w0; add w6,w6,'0'; strb w6,[x2,x4]; add w4,w4,1; mov w0,w5; b u1
u2: mov w0,w4; cbnz w4,u3; mov w5,'0'; strb w5,[x1]; mov w0,1; b u4
u3: cbz w4,u4; sub w4,w4,1; ldrb w5,[x2,x4]; strb w5,[x1],1; b u3
u4: add sp,sp,16; ldp x4,x5,[sp],16; ldp x2,x3,[sp],16; ret
emit_var:
    stp x30,x4,[sp,-16]!; stp x5,x6,[sp,-16]!; mov x4,x2; sub x5,x27,x2; mov w6,0; bl find_var
    cbz x0,ev0; ldrb w3,[x0,20]; cbz w3,evn
    adrp x4,sp_b; add x4,x4,:lo12:sp_b; ldrh w5,[x0,16]; ldrb w6,[x0,21]
evs: cbz w6,ev1; ldrb w3,[x4,x5]; strb w3,[x10,x12]; add x12,x12,1; add w13,w13,1; add w5,w5,1; sub w6,w6,1; b evs
evn: ldrh w0,[x0,16]; add x1,x10,x12; bl u16s; add x12,x12,x0; add w13,w13,w0
ev1: mov w0,1; b evx
ev0: mov w0,0
evx: ldp x5,x6,[sp],16; ldp x30,x4,[sp],16; ret
eval_when:
    stp x30,x19,[sp,-16]!; add x2,x26,5; bl parse_val; mov w19,w3
ews: ldrb w4,[x2]; cmp w4,' '; b.ne ewo; add x2,x2,1; b ews
ewo: ldrb w5,[x2,1]; add x2,x2,1; cmp w5,'='; b.ne ewr; add x2,x2,1
ewr: bl parse_val; cmp w19,w3
    cmp w4,'='; b.eq eq1; cmp w4,'!'; b.eq eq2; cmp w4,'<'; b.eq eq3
    cmp w19,w3; cset w0,ge; b ewx
eq1: cmp w19,w3; cset w0,eq; b ewx
eq2: cmp w19,w3; cset w0,ne; b ewx
eq3: cmp w19,w3; cset w0,le
ewx: ldp x30,x19,[sp],16; ret

// Slaat fn <naam>: ... ret dynamisch op via SYS_MMAP (222)
def_fn:
    stp x30, x19, [sp, #-16]!
    mov x0, #0
    mov x1, #4096
    mov x2, #3
    mov x3, #0x22
    mov x4, #-1
    mov x5, #0
    mov x8, #222
    svc #0
    mov x19, x0
    adrp x2, fn_head
    add x2, x2, :lo12:fn_head
    ldr x3, [x2]
    str x3, [x19, #0]           // next
    str x19, [x2]
    add x3, x26, #3
    sub x4, x27, x3
    str x4, [x19, #8]           // naam-lengte
    mov x5, #0
df_nm:
    cmp x5, x4
    b.ge df_body
    ldrb w6, [x3, x5]
    add x7, x19, #32
    strb w6, [x7, x5]
    add x5, x5, #1
    b df_nm
df_body:
    str x24, [x19, #16]         // body start in src
df_scan:
    cmp x24, x25
    b.ge df_end
    mov x3, x24
df_ws:
    cmp x3, x25
    b.ge df_end
    ldrb w4, [x3]
    cmp w4, #' '
    b.eq df_wsi
    cmp w4, #'\t'
    b.ne df_chk
df_wsi:
    add x3, x3, #1
    b df_ws
df_chk:
    ldrb w4, [x3]
    ldrb w5, [x3, #1]
    ldrb w6, [x3, #2]
    cmp w4, #'r'
    b.ne df_eol
    cmp w5, #'e'
    b.ne df_eol
    cmp w6, #'t'
    b.ne df_eol
    str x3, [x19, #24]          // body einde (voor ret)
df_skip_ret:
    cmp x24, x25
    b.ge df_end
    ldrb w4, [x24], #1
    cmp w4, #'\n'
    b.ne df_skip_ret
    b df_end
df_eol:
    cmp x24, x25
    b.ge df_end
    ldrb w4, [x24], #1
    cmp w4, #'\n'
    b.ne df_eol
    b df_scan
df_end:
    ldp x30, x19, [sp], #16
    ret

// Zoekt functie op naam en zet (x24, x25) tijdelijk op de body
run_fn:
    stp x24, x25, [sp, #-16]!
    stp x30, x19, [sp, #-16]!
    add x3, x26, #5
    sub x4, x27, x3
    adrp x2, fn_head
    add x2, x2, :lo12:fn_head
    ldr x19, [x2]
rf_lp:
    cbz x19, rf_out
    ldr x5, [x19, #8]
    cmp x5, x4
    b.ne rf_nxt
    mov x6, #0
rf_cmp:
    cmp x6, x4
    b.ge rf_hit
    add x7, x19, #32
    ldrb w8, [x7, x6]
    ldrb w9, [x3, x6]
    cmp w8, w9
    b.ne rf_nxt
    add x6, x6, #1
    b rf_cmp
rf_nxt:
    ldr x19, [x19, #0]
    b rf_lp
rf_hit:
    ldr x24, [x19, #16]
    ldr x25, [x19, #24]
    bl loop_ln
rf_out:
    ldp x30, x19, [sp], #16
    ldp x24, x25, [sp], #16
    ret

do_ret:
    stp x30,x19,[sp,-16]!; add x2,x26,4; bl parse_val; mov w19,w3
    adrp x4,rnm; add x4,x4,:lo12:rnm; mov x5,6; mov w6,1; bl find_var
    cbz x0,dr9; strb wzr,[x0,20]; strh w19,[x0,16]
dr9: ldp x30,x19,[sp],16; ret
do_inc:
    stp x24,x25,[sp,-16]!; stp x30,x19,[sp,-16]!; add x2,x26,7
i1: ldrb w3,[x2]; cmp w3,' '; b.eq i2; cmp w3,'"'; b.ne i3
i2: add x2,x2,1; b i1
i3: adrp x4,ifn; add x4,x4,:lo12:ifn; mov x5,0
i4: cmp x2,x27; b.ge i5; ldrb w3,[x2],1; cmp w3,'"'; b.eq i5; strb w3,[x4,x5]; add x5,x5,1; b i4
i5: strb wzr,[x4,x5]; mov x0,-100; mov x1,x4; mov x2,0; mov x3,0; mov x8,56; svc 0
    cmp x0,0; b.lt die_line; mov x19,x0
    mov x0,0; mov x1,65536; mov x2,3; mov x3,0x22; mov x4,-1; mov x5,0; mov x8,222; svc 0
    mov x24,x0; mov x0,x19; mov x1,x24; mov x2,65536; mov x8,63; svc 0; add x25,x24,x0
    mov x0,x19; mov x8,57; svc 0; bl loop_ln
    ldp x30,x19,[sp],16; ldp x24,x25,[sp],16; ret
die_line:
    mov x0,2; adrp x1,epfx; add x1,x1,:lo12:epfx; mov x2,18; mov x8,64; svc 0
    adrp x0,lno; add x0,x0,:lo12:lno; ldr w0,[x0]; adrp x1,enb; add x1,x1,:lo12:enb; bl u16s
    mov x2,x0; mov x0,2; adrp x1,enb; add x1,x1,:lo12:enb; mov x8,64; svc 0
    mov x0,2; adrp x1,emid; add x1,x1,:lo12:emid; mov x2,8; mov x8,64; svc 0
    mov x0,2; mov x1,x26; sub x2,x27,x26; mov x8,64; svc 0
    mov x0,2; adrp x1,enl; add x1,x1,:lo12:enl; mov x2,1; mov x8,64; svc 0
    mov x0,2; mov x8,93; svc 0
emit32:
    str w0, [x10, x11]
    add x11, x11, #4
    ret

parse_u16:
    mov w3, #0
pu_lp:
    cmp x2, x27
    b.ge pu_end
    ldrb w4, [x2], #1
    sub w5, w4, #'0'
    cmp w5, #9
    b.hi pu_end
    mov w6, #10
    mul w3, w3, w6
    add w3, w3, w5
    b pu_lp
pu_end:
    and w3, w3, #0xffff
    ret

flush_say:
    cbz w13, fs_ret
    stp x30, xzr, [sp, #-16]!
    ldr w0, =0xd2800020         // mov x0, #1 (stdout)
    bl emit32
    sub x5, x14, x11
    and w6, w5, #3
    lsl w6, w6, #29
    lsr x7, x5, #2
    ldr w8, =0x7ffff
    and w7, w7, w8
    lsl w7, w7, #5
    orr w0, w6, w7
    ldr w8, =0x10000001         // adr x1, string
    orr w0, w0, w8
    bl emit32
    lsl w0, w13, #5
    ldr w8, =0xd2800002         // movz x2, #len
    orr w0, w0, w8
    bl emit32
    ldr w0, =0xd2800808         // mov x8, #64 (write)
    bl emit32
    ldr w0, =0xd4000001         // svc #0
    bl emit32
    mov w13, #0
    ldp x30, xzr, [sp], #16
fs_ret:
    ret

.section .rodata
out_fn: .asciz "out.d64bin"
rnm: .ascii "result"
epfx: .ascii "[DirectA64] Line  "
emid: .ascii ": error:"
enl: .ascii "\n"
tmp_fn: .asciz ".d64_tmp"
empty_s: .asciz ""
.balign 8
empty_arr: .quad 0
sv_c: .ascii "\x1b[2J\x1b[H"
sv_2: .ascii "\x1b[36m[2D] +----+\n| ## |\n+----+\x1b[0m\n"
sv_3: .ascii "\x1b[33m[3D]  +---+\n /   /|\n+---+ |\n+---+/\x1b[0m\n"
ppm_hdr: .ascii "P6\n64 64\n255\n" 
vk_path: .asciz "/system/lib64/libvulkan.so"
sv_vk: .ascii "[VK] libvulkan.so gecheckt\n   "
sv_pyr: .ascii "\x1b[35m[3D]   ^\n  / \\\n /___\\\x1b[0m\n"
sv_sph: .ascii "\x1b[32m[3D]  ___\n /   \\\n \\___/\x1b[0m\n"
.section .data
.balign 8
elf:
    .byte 0x7f,'E','L','F',2,1,1,0
    .quad 0
    .hword 2, 183
    .word 1
    .quad 0x400078, 64, 0
    .word 0
    .hword 64, 56, 1, 0, 0, 0
    .word 1, 5
    .quad 0, 0x400000, 0x400000, 0, 0, 0x10000
    .skip 8072

.section .bss
.balign 8
src: .skip 16384
var_head: .skip 8
fn_head: .skip 8
lno: .skip 4
enb: .skip 16
ifn: .skip 128
sp_b: .skip 4096
sp_i: .skip 8
