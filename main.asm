    cpu 68000
    padding off
    supmode on

; ===========================================================================
; Vector Table & Mega Drive Header ($000000 - $0001FF)
; ===========================================================================
    dc.l $00FFFFFE, EntryPoint
    rept 26
    dc.l ErrorTrap
    endm
    dc.l HBlank, ErrorTrap, VBlank, ErrorTrap
    rept 32
    dc.l ErrorTrap
    endm

    dc.b "SEGA MEGA DRIVE (C)SEGA 2026.DEC"
    dc.b "SONIC HYBRID ENGINE                             "
    dc.b "SONIC HYBRID ENGINE                             "
    dc.b "GM 00000000-00"
    dc.w $0000
    dc.b "J               "
    dc.l $00000000, EndOfROM-1, $00FF0000, $00FFFFFF
    dc.b "                        "
    dc.b "                                        "
    dc.b "JUE             "

; ===========================================================================
; RAM Variables ($FF0000)
; ===========================================================================
    phase $00FF0000
VBlank_Flag:      ds.b 1
                  ds.b 1
Joypad_Held:      ds.b 1
Joypad_Press:     ds.b 1
Current_Zone:     ds.b 1
Sonic_Air:        ds.b 1
Sonic_DoubleJump: ds.b 1
Insta_Timer:      ds.b 1
Sonic_X:          ds.w 1
Sonic_Y:          ds.w 1
Sonic_XVel:       ds.w 1
Sonic_YVel:       ds.w 1
    dephase

; ===========================================================================
; Init & Main Loop
; ===========================================================================
EntryPoint:
    move    #$2700,sr
    move.b  ($A10001).l,d0
    andi.b  #$0F,d0
    beq.s   skip_tmss
    move.l  #$53454741,($A14000).l
skip_tmss:
    move.b  #$40,($A10009).l

    lea     ($FF0000).l,a0
    move.w  #$3FFF,d0
    moveq   #0,d1
clear_ram:
    move.l  d1,(a0)+
    dbf     d0,clear_ram

    lea     ($C00004).l,a6
    lea     ($C00000).l,a5
    move.w  #$8004,(a6)
    move.w  #$8164,(a6)
    move.w  #$8230,(a6)
    move.w  #$8407,(a6)
    move.w  #$856E,(a6)
    move.w  #$8700,(a6)
    move.w  #$8B00,(a6)
    move.w  #$8C81,(a6)
    move.w  #$8F02,(a6)
    move.w  #$9001,(a6)

    ; Generate Simple Tiles (Tile 1 = Sonic Blue, Tile 2 = Insta-Shield White, Tile 3 = Floor)
    move.l  #$40200000,(a6)
    moveq   #7,d0
gen_sonic_tile:
    move.l  #$44444444,(a5)
    dbf     d0,gen_sonic_tile
    moveq   #7,d0
gen_insta_tile:
    move.l  #$11111111,(a5)
    dbf     d0,gen_insta_tile
    moveq   #7,d0
gen_floor_tile:
    move.l  #$22223333,(a5)
    dbf     d0,gen_floor_tile

    ; Load Sonic Palette (Color 1=White, 2=Green/Primary, 3=Brown/Secondary, 4=Sonic Blue)
    move.l  #$C0000000,(a6)
    move.w  #$0E40,(a5)
    move.w  #$0EEE,(a5)
    move.w  #$00E0,(a5)
    move.w  #$026A,(a5)
    move.w  #$0E60,(a5)

    move.w  #160,(Sonic_X).l
    move.w  #160,(Sonic_Y).l
    bsr.w   Load_Zone
    move    #$2300,sr

MainLoop:
    move.b  #1,(VBlank_Flag).l
wait_vb:
    tst.b   (VBlank_Flag).l
    bne.s   wait_vb

    bsr.s   Read_Joypad
    bsr.w   Update_Sonic
    bsr.w   Draw_Sonic

    btst    #7,(Joypad_Press).l
    beq.s   MainLoop
    addq.b  #1,(Current_Zone).l
    cmpi.b  #5,(Current_Zone).l
    blt.s   do_load
    clr.b   (Current_Zone).l
do_load:
    bsr.w   Load_Zone
    bra.s   MainLoop

Read_Joypad:
    lea     ($A10003).l,a0
    move.b  #$40,(a0)
    nop
    move.b  (a0),d0
    andi.b  #$3F,d0
    move.b  #$00,(a0)
    nop
    move.b  (a0),d1
    andi.b  #$30,d1
    lsl.b   #2,d1
    or.b    d1,d0
    not.b   d0
    move.b  (Joypad_Held).l,d1
    eor.b   d0,d1
    move.b  d0,(Joypad_Held).l
    and.b   d0,d1
    move.b  d1,(Joypad_Press).l
    rts

; ===========================================================================
; Sonic Movement, Jump & Insta-Shield
; ===========================================================================
Update_Sonic:
    move.b  (Joypad_Held).l,d0
    move.b  (Joypad_Press).l,d1
    move.w  (Sonic_XVel).l,d2

    btst    #2,d0
    beq.s   chk_r
    subi.w  #$0020,d2
chk_r:
    btst    #3,d0
    beq.s   fric
    addi.w  #$0020,d2
fric:
    andi.b  #$0C,d0
    bne.s   mov_x
    asr.w   #1,d2
mov_x:
    move.w  d2,(Sonic_XVel).l
    asr.w   #8,d2
    add.w   d2,(Sonic_X).l

    andi.b  #$70,d1
    beq.s   grav
    tst.b   (Sonic_Air).l
    bne.s   do_insta
    move.w  #-$0680,(Sonic_YVel).l
    move.b  #1,(Sonic_Air).l
    bra.s   grav
do_insta:
    tst.b   (Sonic_DoubleJump).l
    bne.s   grav
    move.b  #1,(Sonic_DoubleJump).l
    move.b  #8,(Insta_Timer).l

grav:
    tst.b   (Sonic_Air).l
    beq.s   timers
    move.w  (Sonic_YVel).l,d2
    addi.w  #$0038,d2
    move.w  d2,(Sonic_YVel).l
    asr.w   #8,d2
    add.w   d2,(Sonic_Y).l
    cmpi.w  #160,(Sonic_Y).l
    blt.s   timers
    move.w  #160,(Sonic_Y).l
    clr.w   (Sonic_YVel).l
    clr.b   (Sonic_Air).l
    clr.b   (Sonic_DoubleJump).l

timers:
    tst.b   (Insta_Timer).l
    beq.s   upd_end
    subq.b  #1,(Insta_Timer).l
upd_end:
    rts

Draw_Sonic:
    lea     ($C00004).l,a6
    lea     ($C00000).l,a5
    move.l  #$5C000003,(a6)

    ; Sprite 1: Sonic (16x16 or 24x24)
    move.w  (Sonic_Y).l,d0
    addi.w  #112,d0
    move.w  d0,(a5)
    move.w  #$0501,(a5)
    move.w  #$0001,(a5)
    move.w  (Sonic_X).l,d0
    addi.w  #120,d0
    move.w  d0,(a5)

    ; Sprite 2: Insta-Shield Flash (32x32 around Sonic)
    tst.b   (Insta_Timer).l
    beq.s   hide_insta
    move.w  (Sonic_Y).l,d0
    addi.w  #104,d0
    move.w  d0,(a5)
    move.w  #$0F00,(a5)
    move.w  #$0002,(a5)
    move.w  (Sonic_X).l,d0
    addi.w  #112,d0
    move.w  d0,(a5)
    rts
hide_insta:
    clr.l   (a5)
    clr.l   (a5)
    rts

; ===========================================================================
; Zone Switcher (0=GHZ, 1=SYZ, 2=CPZ, 3=MGZ, 4=FBZ)
; ===========================================================================
Load_Zone:
    lea     ($C00004).l,a6
    lea     ($C00000).l,a5
    moveq   #0,d0
    move.b  (Current_Zone).l,d0
    mulu.w  #6,d0
    lea     (Zone_Colors).l,a0
    adda.w  d0,a0

    move.l  #$C0000000,(a6)
    move.w  (a0)+,(a5)
    move.l  #$C0040000,(a6)
    move.w  (a0)+,(a5)
    move.w  (a0)+,(a5)

    move.l  #$4B000003,(a6)
    moveq   #39,d0
floor_loop:
    move.w  #$0003,(a5)
    dbf     d0,floor_loop
    rts

Zone_Colors:
    dc.w $0E40, $00E0, $026A    ; 0: Green Hill (Blue sky, Green/Brown ground)
    dc.w $0826, $00CE, $0A48    ; 1: Spring Yard (Purple sky, Gold/Violet ground)
    dc.w $0402, $0E80, $0EE0    ; 2: Chemical Plant (Dark sky, Blue/Yellow ground)
    dc.w $0E86, $06C8, $08AC    ; 3: Marble Garden (Light sky, Stone/Teal ground)
    dc.w $0A64, $0668, $00AE    ; 4: Flying Battery (Storm sky, Steel/Orange ground)

VBlank:
    clr.b   (VBlank_Flag).l
    rte
HBlank:
    rte
ErrorTrap:
    bra.s   ErrorTrap
EndOfROM:
    end
