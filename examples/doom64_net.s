.global _start

.section .text
_start:
    // socket(AF_INET=2, SOCK_STREAM=1, 0) -> syscall 198
    mov x0, #2
    mov x1, #1
    mov x2, #0
    mov x8, #198
    svc #0
    mov x19, x0                 // x19 = server fd

    // bind(server_fd, 0.0.0.0:8080, 16) -> syscall 200
    mov x0, x19
    adrp x1, sockaddr
    add x1, x1, :lo12:sockaddr
    mov x2, #16
    mov x8, #200
    svc #0

    // listen(server_fd, 8) -> syscall 201
    mov x0, x19
    mov x1, #8
    mov x8, #201
    svc #0

accept_loop:
    // accept(server_fd, NULL, NULL) -> syscall 202
    mov x0, x19
    mov x1, #0
    mov x2, #0
    mov x3, #0
    mov x8, #242
    svc #0
    cmp x0, #0
    b.lt accept_loop
    mov x20, x0                 // x20 = client fd

    // Lees HTTP-request weg
    mov x0, x20
    adrp x1, req_buf
    add x1, x1, :lo12:req_buf
    mov x2, #1024
    mov x8, #63
    svc #0

    // Stuur HTTP-response met echte 3D-canvas dungeon
    mov x0, x20
    adrp x1, http_resp
    add x1, x1, :lo12:http_resp
    ldr x2, =http_resp_len
    mov x8, #64
    svc #0

    // Sluit client-verbinding netjes af
    mov x0, x20
    mov x8, #57
    svc #0
    b accept_loop

.section .rodata
.balign 4
opt_one:
    .word 1
sockaddr:
    .hword 2                    // AF_INET
    .hword 0x911f               // poort 8080 in big-endian (0x1f90)
    .word 0                     // 0.0.0.0
    .quad 0

http_resp:
    .ascii "HTTP/1.1 200 OK\r\n"
    .ascii "Content-Type: text/html; charset=utf-8\r\n"
    .ascii "Connection: close\r\n\r\n"
    .ascii "<!doctype html><html><body style='margin:0;background:#111;color:#eee;font-family:monospace;text-align:center'>"
    .ascii "<canvas id=c width=640 height=360 style='width:100vw;max-width:900px;image-rendering:pixelated'></canvas>"
    .ascii "<div style='display:grid;grid-template-columns:repeat(3,76px);gap:8px;justify-content:center;margin:12px auto;user-select:none;touch-action:none'>"
    .ascii "<span></span><button onpointerdown='k.w=1' onpointerup='k.w=0' onpointercancel='k.w=0' style='height:60px;font-size:22px'>W</button><span></span>"
    .ascii "<button onpointerdown='k.a=1' onpointerup='k.a=0' onpointercancel='k.a=0' style='height:60px;font-size:22px'>A</button>"
    .ascii "<button onpointerdown='k.s=1' onpointerup='k.s=0' onpointercancel='k.s=0' style='height:60px;font-size:22px'>S</button>"
    .ascii "<button onpointerdown='k.d=1' onpointerup='k.d=0' onpointercancel='k.d=0' style='height:60px;font-size:22px'>D</button></div>"
    .ascii "<script>"
    .ascii "const c=document.getElementById('c'),g=c.getContext('2d'),W=c.width,H=c.height;"
    .ascii "const M=['11111111','10000201','10000001','10200001','10201101','10000001','10020001','11111111'];"
    .ascii "let px=2.5,py=2.5,a=0,k={};"
    .ascii "onkeydown=e=>k[e.key.toLowerCase()]=1;onkeyup=e=>k[e.key.toLowerCase()]=0;"
    .ascii "function hit(x,y){return M[y|0]?.[x|0]!=='0';}"
    .ascii "function loop(){"
    .ascii "if(k.a||k.arrowleft)a-=0.05;if(k.d||k.arrowright)a+=0.05;"
    .ascii "let dx=Math.cos(a)*0.06,dy=Math.sin(a)*0.06;"
    .ascii "if(k.w||k.arrowup){if(!hit(px+dx,py))px+=dx;if(!hit(px,py+dy))py+=dy;}"
    .ascii "if(k.s||k.arrowdown){if(!hit(px-dx,py))px-=dx;if(!hit(px,py-dy))py-=dy;}"
    .ascii "g.fillStyle='#1b2230';g.fillRect(0,0,W,H/2);g.fillStyle='#2b2520';g.fillRect(0,H/2,W,H/2);"
    .ascii "for(let x=0;x<W;x+=2){let ra=a+(x/W-0.5)*1.1,rx=px,ry=py,cx=Math.cos(ra)*0.03,cy=Math.sin(ra)*0.03,d=0;"
    .ascii "while(!hit(rx,ry)&&d<16){rx+=cx;ry+=cy;d+=0.03;}"
    .ascii "d*=Math.cos(ra-a);let h=Math.min(H,H/(d+0.05)),t=M[ry|0]?.[rx|0]==='2',s=Math.max(30,220-d*18)|0;"
    .ascii "g.fillStyle=t?`rgb(${s},${s/2|0},40)`:`rgb(${s/2|0},${s*0.8|0},${s})`;g.fillRect(x,(H-h)/2,2,h);}"
    .ascii "for(let y=0;y<8;y++)for(let x=0;x<8;x++){g.fillStyle=M[y][x]==='0'?'#222':'#888';g.fillRect(10+x*10,10+y*10,9,9);}"
    .ascii "g.fillStyle='#f33';g.fillRect(8+px*10,8+py*10,4,4);"
    .ascii "requestAnimationFrame(loop);}loop();"
    .ascii "</script></body></html>"
http_resp_end:
.equ http_resp_len, http_resp_end - http_resp

.section .bss
.balign 8
req_buf:
    .skip 1024
