.global _start

.equ COLS, 64
.equ ROWS, 22
.equ TCGETS, 0x5401
.equ TCSETS, 0x5402

.section .text
_start:
    // Originele termios opslaan en raw/non-canonical aanzetten
    mov x0, #0
    ldr x1, =TCGETS
    adrp x2, term_orig
    add x2, x2, :lo12:term_orig
    mov x8, #29                 // SYS_IOCTL
    svc #0

    adrp x1, term_orig
    add x1, x1, :lo12:term_orig
    adrp x2, term_raw
    add x2, x2, :lo12:term_raw
    mov x3, #60
copy_term:
    ldrb w4, [x1], #1
    strb w4, [x2], #1
    subs x3, x3, #1
    b.ne copy_term

    adrp x2, term_raw
    add x2, x2, :lo12:term_raw
    ldr w4, [x2, #12]           // c_lflag
    mov w5, #0x0a
    bic w4, w4, w5           // ICANON | ECHO uit
    str w4, [x2, #12]
    mov x0, #0
    ldr x1, =TCSETS
    mov x8, #29
    svc #0

    // 64 KB framebuffer via mmap (222)
    mov x0, #0
    mov x1, #65536
    mov x2, #3
    mov x3, #0x22
    mov x4, #-1
    mov x5, #0
    mov x8, #222
    svc #0
    mov x19, x0                 // x19 = framebuffer basis

    // Spelerstart (8.8 fixed-point): px = 2.5 (640), py = 2.5 (640), ang = 0 (0..63)
    mov x20, #640               // px
    mov x21, #640               // py
    mov x22, #0                 // kijkhoek (0..63)

game_loop:
    // Cursor naar linksboven: "\x1b[H"
    mov x23, x19
    mov w0, #0x1b
    strb w0, [x23], #1
    mov w0, #'['
    strb w0, [x23], #1
    mov w0, #'H'
    strb w0, [x23], #1

    // Raycast per kolom (x24 = 0..COLS-1)
    mov x24, #0
col_loop:
    cmp x24, #COLS
    b.ge col_done

    // Straalhoek = (ang + (col - 32) / 4) & 63
    sub x0, x24, #32
    asr x0, x0, #2
    add x0, x22, x0
    and x0, x0, #63

    adrp x1, cos_lut
    add x1, x1, :lo12:cos_lut
    ldrsh x25, [x1, x0, lsl #1] // dx (8.8)
    adrp x1, sin_lut
    add x1, x1, :lo12:sin_lut
    ldrsh x26, [x1, x0, lsl #1] // dy (8.8)

    mov x27, x20                // rx = px
    mov x28, x21                // ry = py
    mov x9, #1                  // dist (1..36)
march:
    add x27, x27, x25, asr #2
    add x28, x28, x26, asr #2
    asr x2, x27, #8             // map_x
    asr x3, x28, #8             // map_y
    and x2, x2, #7
    and x3, x3, #7
    lsl x3, x3, #3
    add x3, x3, x2
    adrp x4, map8x8
    add x4, x4, :lo12:map8x8
    ldrb w5, [x4, x3]
    cbnz w5, hit_wall
    add x9, x9, #1
    cmp x9, #36
    b.lt march
hit_wall:
    // Bewaar muurhoogte en kleurcode in kolom-arrays op framebuffer+48000
    add x4, x19, #12, lsl #12
    strb w9, [x4, x24]
    add x4, x19, #12, lsl #12
    add x4, x4, #128
    strb w5, [x4, x24]

    add x24, x24, #1
    b col_loop
col_done:

    // Schrijf scherm (ROWS x COLS) naar framebuffer
    mov x10, #0                 // y = 0..ROWS-1
row_loop:
    cmp x10, #ROWS
    b.ge frame_ready
    mov x11, #0                 // x = 0..COLS-1
pix_loop:
    cmp x11, #COLS
    b.ge row_nl

    add x4, x19, #12, lsl #12
    ldrb w9, [x4, x11]          // dist
    add x4, x19, #12, lsl #12
    add x4, x4, #128
    ldrb w5, [x4, x11]          // muurtype (0, 1, 2)

    // half_h = clamp(110 / dist, 1, 10)
    mov x6, #110
    udiv x6, x6, x9
    cmp x6, #10
    b.le hh_ok
    mov x6, #10
hh_ok:
    mov x7, #11
    sub x8, x7, x6              // top
    add x7, x7, x6              // bot

    cmp x10, x8
    b.lt draw_ceil
    cmp x10, x7
    b.gt draw_floor

    // Muur (dichterbij = '#' / '=', verder = ':' / '.')
    cmp w5, #2
    b.eq wall_alt
    mov w0, #'#'
    cmp x9, #12
    b.lt put_ch
    mov w0, #'='
    cmp x9, #22
    b.lt put_ch
    mov w0, #':'
    b put_ch
wall_alt:
    mov w0, #'@'
    cmp x9, #14
    b.lt put_ch
    mov w0, #'+'
    b put_ch
draw_ceil:
    mov w0, #' '
    b put_ch
draw_floor:
    mov w0, #'.'
    cmp x10, #16
    b.lt put_ch
    mov w0, #','
put_ch:
    strb w0, [x23], #1
    add x11, x11, #1
    b pix_loop
row_nl:
    mov w0, #'\n'
    strb w0, [x23], #1
    add x10, x10, #1
    b row_loop

frame_ready:
    // HUD-regel onderaan
    adrp x1, hud_txt
    add x1, x1, :lo12:hud_txt
    mov x2, #32
hud_cp:
    ldrb w0, [x1], #1
    strb w0, [x23], #1
    subs x2, x2, #1
    b.ne hud_cp

    // Heel frame in één SYS_WRITE (64) naar stdout
    mov x0, #1
    mov x1, x19
    sub x2, x23, x19
    mov x8, #64
    svc #0

    // Wacht op 1 toets via SYS_READ (63)
    mov x0, #0
    adrp x1, key_buf
    add x1, x1, :lo12:key_buf
    mov x2, #1
    mov x8, #63
    svc #0
    cmp x0, #1
    b.lt cleanup

    adrp x1, key_buf
    add x1, x1, :lo12:key_buf
    ldrb w0, [x1]
    cmp w0, #'q'
    b.eq cleanup
    cmp w0, #'a'
    b.eq turn_l
    cmp w0, #'d'
    b.eq turn_r
    cmp w0, #'w'
    b.eq move_f
    cmp w0, #'s'
    b.eq move_b
    b game_loop

turn_l:
    sub x22, x22, #2
    and x22, x22, #63
    b game_loop
turn_r:
    add x22, x22, #2
    and x22, x22, #63
    b game_loop

move_f:
    adrp x1, cos_lut
    add x1, x1, :lo12:cos_lut
    ldrsh x2, [x1, x22, lsl #1]
    adrp x1, sin_lut
    add x1, x1, :lo12:sin_lut
    ldrsh x3, [x1, x22, lsl #1]
    add x4, x20, x2, asr #1
    add x5, x21, x3, asr #1
    b try_move

move_b:
    adrp x1, cos_lut
    add x1, x1, :lo12:cos_lut
    ldrsh x2, [x1, x22, lsl #1]
    adrp x1, sin_lut
    add x1, x1, :lo12:sin_lut
    ldrsh x3, [x1, x22, lsl #1]
    sub x4, x20, x2, asr #1
    sub x5, x21, x3, asr #1

try_move:
    asr x6, x4, #8
    asr x7, x5, #8
    and x6, x6, #7
    and x7, x7, #7
    lsl x7, x7, #3
    add x7, x7, x6
    adrp x8, map8x8
    add x8, x8, :lo12:map8x8
    ldrb w9, [x8, x7]
    cbnz w9, game_loop
    mov x20, x4
    mov x21, x5
    b game_loop

cleanup:
    // Termios herstellen + munmap(x19, 65536) + dsb sy + exit(0)
    mov x0, #0
    ldr x1, =TCSETS
    adrp x2, term_orig
    add x2, x2, :lo12:term_orig
    mov x8, #29
    svc #0

    mov x0, x19
    mov x1, #65536
    mov x8, #215
    svc #0

    dsb sy
    mov x0, #0
    mov x8, #93
    svc #0

.section .rodata
hud_txt:
    .ascii "[DOOM64] w/s=loop a/d=draai q=ok"
map8x8:
    .byte 1,1,1,1,1,1,1,1
    .byte 1,0,0,0,0,2,0,1
    .byte 1,0,0,0,0,0,0,1
    .byte 1,0,2,0,0,0,0,1
    .byte 1,0,2,0,1,1,0,1
    .byte 1,0,0,0,0,0,0,1
    .byte 1,0,0,2,0,0,0,1
    .byte 1,1,1,1,1,1,1,1
.balign 2
cos_lut:
    .hword  256, 255, 251, 245, 237, 226, 213, 198
    .hword  181, 162, 142, 121,  98,  74,  50,  25
    .hword    0, -25, -50, -74, -98,-121,-142,-162
    .hword -181,-198,-213,-226,-237,-245,-251,-255
    .hword -256,-255,-251,-245,-237,-226,-213,-198
    .hword -181,-162,-142,-121, -98, -74, -50, -25
    .hword    0,  25,  50,  74,  98, 121, 142, 162
    .hword  181, 198, 213, 226, 237, 245, 251, 255
sin_lut:
    .hword    0,  25,  50,  74,  98, 121, 142, 162
    .hword  181, 198, 213, 226, 237, 245, 251, 255
    .hword  256, 255, 251, 245, 237, 226, 213, 198
    .hword  181, 162, 142, 121,  98,  74,  50,  25
    .hword    0, -25, -50, -74, -98,-121,-142,-162
    .hword -181,-198,-213,-226,-237,-245,-251,-255
    .hword -256,-255,-251,-245,-237,-226,-213,-198
    .hword -181,-162,-142,-121, -98, -74, -50, -25

.section .bss
.balign 8
term_orig: .skip 64
term_raw:  .skip 64
key_buf:   .skip 4
