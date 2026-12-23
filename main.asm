    cpu 68000
    padding off
    supmode on

; ===========================================================================
; Vector Table ($000000 - $0000FF)
; ===========================================================================
    dc.l $00FFFFFE          ; Initial Stack Pointer
    dc.l EntryPoint         ; Start address (Reset)
    dc.l ErrorTrap          ; Bus Error
    dc.l ErrorTrap          ; Address Error
    dc.l ErrorTrap          ; Illegal Instruction
    dc.l ErrorTrap          ; Zero Divide
    dc.l ErrorTrap          ; CHK Instruction
    dc.l ErrorTrap          ; TRAPV Instruction
    dc.l ErrorTrap          ; Privilege Violation
    dc.l ErrorTrap          ; Trace
    dc.l ErrorTrap          ; Line 1010 Emulator
    dc.l ErrorTrap          ; Line 1111 Emulator
    rept 16
    dc.l ErrorTrap          ; Reserved vectors
    endm
    dc.l HBlank             ; Horizontal Interrupt (H-Int)
    dc.l ErrorTrap          ; Level 5 Interrupt
    dc.l VBlank             ; Vertical Interrupt (V-Int)
    dc.l ErrorTrap          ; Level 7 Interrupt
    rept 32
    dc.l ErrorTrap          ; TRAP #0 - #15 & others
    endm

; ===========================================================================
; Sega Mega Drive ROM Header ($000100 - $0001FF)
; ===========================================================================
    dc.b "SEGA MEGA DRIVE "
    dc.b "(C)SEGA 2026.DEC"
    dc.b "SONIC HYBRID ENGINE                             "
    dc.b "SONIC HYBRID ENGINE                             "
    dc.b "GM 00000000-00"
    dc.w $0000
    dc.b "J               "
    dc.l $00000000
    dc.l EndOfROM-1
    dc.l $00FF0000
    dc.l $00FFFFFF
    dc.b "            "
    dc.b "            "
    dc.b "                                        "
    dc.b "JUE             "

; ===========================================================================
; Work RAM Definitions ($FF0000 - $FFFFFF)
; ===========================================================================
    phase $00FF0000
RAM_Start:
VBlank_Flag:      ds.b 1
                  ds.b 1
Joypad_Held:      ds.b 1
Joypad_Press:     ds.b 1
Frame_Counter:    ds.l 1
Current_Zone:     ds.b 1
Current_Act:      ds.b 1
Sonic_X:          ds.w 1
Sonic_Y:          ds.w 1
Sonic_XVel:       ds.w 1
Sonic_YVel:       ds.w 1
Sonic_Air:        ds.b 1
Sonic_Flip:       ds.b 1
Sonic_DoubleJump: ds.b 1
Insta_Timer:      ds.b 1
RAM_End:
    dephase

; ===========================================================================
; Entry Point & Hardware Init
; ===========================================================================
EntryPoint:
    move    #$2700,sr

    move.b  ($A10001).l,d0
    andi.b  #$0F,d0
    beq.s   skip_tmss
    move.l  #$53454741,($A14000).l
skip_tmss:

    move.b  #$40,($A10009).l
    move.b  #$40,($A1000B).l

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
    move.w  #$833C,(a6)
    move.w  #$8407,(a6)
    move.w  #$856E,(a6)
    move.w  #$8700,(a6)
    move.w  #$8B00,(a6)
    move.w  #$8C81,(a6)
    move.w  #$8D37,(a6)
    move.w  #$8F02,(a6)
    move.w  #$9001,(a6)

    move.l  #$40000000,(a6)
    move.w  #$3FFF,d0
clear_vram:
    move.l  d1,(a5)
    dbf     d0,clear_vram

    ; Load Sonic Palette
    lea     (Pal_Sonic).l,a0
    move.l  #$C0000000,(a6)
    moveq   #15,d0
load_pal:
    move.w  (a0)+,(a5)
    dbf     d0,load_pal

    ; Load Sonic Tiles
    lea     (Art_Sonic).l,a0
    move.l  #$40200000,(a6)
    move.w  #((Art_Sonic_End-Art_Sonic)/4)-1,d0
load_art:
    move.l  (a0)+,(a5)
    dbf     d0,load_art

    bsr.w   Init_Sonic
    bsr.w   Load_Current_Zone
    move    #$2300,sr

; ===========================================================================
; Main Game Loop
; ===========================================================================
MainLoop:
    bsr.w   Wait_VBlank
    bsr.w   Read_Joypad
    addq.l  #1,(Frame_Counter).l

    bsr.w   Update_Sonic
    bsr.w   Draw_Sonic

    btst    #7,(Joypad_Press).l
    beq.s   no_zone_switch
    addq.b  #1,(Current_Zone).l
    cmpi.b  #5,(Current_Zone).l
    blt.s   load_next
    clr.b   (Current_Zone).l
load_next:
    bsr.w   Load_Current_Zone
no_zone_switch:

    bra.s   MainLoop

Wait_VBlank:
    move.b  #1,(VBlank_Flag).l
wait_vb:
    tst.b   (VBlank_Flag).l
    bne.s   wait_vb
    rts

Read_Joypad:
    lea     ($A10003).l,a0
    move.b  #$40,(a0)
    nop
    nop
    move.b  (a0),d0
    andi.b  #$3F,d0
    move.b  #$00,(a0)
    nop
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
; Sonic Physics & Insta-Shield
; ===========================================================================
Init_Sonic:
    move.w  #160,(Sonic_X).l
    move.w  #160,(Sonic_Y).l
    clr.w   (Sonic_XVel).l
    clr.w   (Sonic_YVel).l
    clr.b   (Sonic_Air).l
    clr.b   (Sonic_Flip).l
    clr.b   (Sonic_DoubleJump).l
    clr.b   (Insta_Timer).l
    rts

Update_Sonic:
    move.b  (Joypad_Held).l,d0
    move.b  (Joypad_Press).l,d1
    move.w  (Sonic_XVel).l,d2

    btst    #2,d0
    beq.s   not_left
    move.b  #1,(Sonic_Flip).l
    subi.w  #$0018,d2
    cmpi.w  #-$0600,d2
    bge.s   not_left
    move.w  #-$0600,d2
not_left:
    btst    #3,d0
    beq.s   not_right
    clr.b   (Sonic_Flip).l
    addi.w  #$0018,d2
    cmpi.w  #$0600,d2
    ble.s   not_right
    move.w  #$0600,d2
not_right:
    andi.b  #$0C,d0
    bne.s   apply_x
    tst.w   d2
    beq.s   apply_x
    bmi.s   fric_left
    subi.w  #$0010,d2
    bpl.s   apply_x
    moveq   #0,d2
    bra.s   apply_x
fric_left:
    addi.w  #$0010,d2
    bmi.s   apply_x
    moveq   #0,d2
apply_x:
    move.w  d2,(Sonic_XVel).l
    asr.w   #8,d2
    add.w   d2,(Sonic_X).l

    cmpi.w  #24,(Sonic_X).l
    bge.s   check_right_edge
    move.w  #24,(Sonic_X).l
    clr.w   (Sonic_XVel).l
check_right_edge:
    cmpi.w  #296,(Sonic_X).l
    ble.s   check_jump
    move.w  #296,(Sonic_X).l
    clr.w   (Sonic_XVel).l

check_jump:
    andi.b  #$70,d1
    beq.s   gravity
    tst.b   (Sonic_Air).l
    bne.s   try_instashield
    move.w  #-$0680,(Sonic_YVel).l
    move.b  #1,(Sonic_Air).l
    clr.b   (Sonic_DoubleJump).l
    bra.s   gravity

try_instashield:
    tst.b   (Sonic_DoubleJump).l
    bne.s   gravity
    move.b  #1,(Sonic_DoubleJump).l
    move.b  #7,(Insta_Timer).l

gravity:
    tst.b   (Sonic_Air).l
    beq.s   update_timers
    move.w  (Sonic_YVel).l,d2
    addi.w  #$0038,d2
    move.w  d2,(Sonic_YVel).l
    asr.w   #8,d2
    add.w   d2,(Sonic_Y).l

    cmpi.w  #160,(Sonic_Y).l
    blt.s   update_timers
    move.w  #160,(Sonic_Y).l
    clr.w   (Sonic_YVel).l
    clr.b   (Sonic_Air).l
    clr.b   (Sonic_DoubleJump).l

update_timers:
    tst.b   (Insta_Timer).l
    beq.s   done_sonic
    subq.b  #1,(Insta_Timer).l
done_sonic:
    rts

Draw_Sonic:
    lea     ($C00004).l,a6
    lea     ($C00000).l,a5
    move.l  #$5C000003,(a6)

    moveq   #0,d0
    tst.b   (Sonic_Air).l
    beq.s   got_frame
    moveq   #1,d0
    tst.b   (Insta_Timer).l
    beq.s   got_frame
    moveq   #2,d0
got_frame:
    lea     (Map_Sonic).l,a0
    add.w   d0,d0
    adda.w  (a0,d0.w),a0

    move.w  (a0)+,d7
    subq.w  #1,d7
    moveq   #1,d6

piece_loop:
    move.b  (a0)+,d0
    ext.w   d0
    add.w   (Sonic_Y).l,d0
    addi.w  #128,d0
    move.w  d0,(a5)

    move.b  (a0)+,d0
    lsl.w   #8,d0
    tst.w   d7
    beq.s   last_link
    or.b    d6,d0
    addq.b  #1,d6
last_link:
    move.w  d0,(a5)

    move.w  (a0)+,d0
    tst.b   (Sonic_Flip).l
    beq.s   no_flip
    bset    #11,d0
no_flip:
    move.w  d0,(a5)

    move.w  (a0)+,d0
    tst.b   (Sonic_Flip).l
    beq.s   normal_x
    neg.w   d0
    subi.w  #24,d0
normal_x:
    add.w   (Sonic_X).l,d0
    addi.w  #128,d0
    move.w  d0,(a5)

    dbf     d7,piece_loop
    rts

; ===========================================================================
; Zone Manager (0=GHZ, 1=SYZ, 2=CPZ, 3=MGZ, 4=FBZ)
; ===========================================================================
Load_Current_Zone:
    lea     ($C00004).l,a6
    lea     ($C00000).l,a5

    moveq   #0,d0
    move.b  (Current_Zone).l,d0
    lsl.w   #2,d0
    lea     (Zone_Table).l,a1
    movea.l (a1,d0.w),a1

    movea.l (a1)+,a0
    move.l  #$C0200000,(a6)
    moveq   #15,d0
load_zpal:
    move.w  (a0)+,(a5)
    dbf     d0,load_zpal

    move.l  #$C0000000,(a6)
    move.w  (a1)+,(a5)

    movea.l (a1)+,a0
    move.l  #$48000000,(a6)
    move.w  #31,d0
load_zart:
    move.l  (a0)+,(a5)
    dbf     d0,load_zart

    move.l  #$4B000003,(a6)
    moveq   #39,d0
draw_floor_top:
    move.w  #$2040,(a5)
    dbf     d0,draw_floor_top

    move.l  #$4B800003,(a6)
    moveq   #39,d0
draw_floor_bot:
    move.w  #$2041,(a5)
    dbf     d0,draw_floor_bot
    rts

Zone_Table:
    dc.l Header_GHZ
    dc.l Header_SYZ
    dc.l Header_CPZ
    dc.l Header_MGZ
    dc.l Header_FBZ

Header_GHZ:
    dc.l Pal_GHZ
    dc.w $0E40
    dc.l Art_GHZ_Floor

Header_SYZ:
    dc.l Pal_SYZ
    dc.w $0826
    dc.l Art_SYZ_Floor

Header_CPZ:
    dc.l Pal_CPZ
    dc.w $0402
    dc.l Art_CPZ_Floor

Header_MGZ:
    dc.l Pal_MGZ
    dc.w $0E86
    dc.l Art_MGZ_Floor

Header_FBZ:
    dc.l Pal_FBZ
    dc.w $0A64
    dc.l Art_FBZ_Floor

Pal_GHZ:
    dc.w $0000, $00E0, $00A0, $0060, $026A, $0048, $0024, $04AE
    dc.w $0EEE, $0CCC, $0888, $0444, $00EE, $008E, $000E, $0000
Pal_SYZ:
    dc.w $0000, $00CE, $008E, $004A, $0A48, $0626, $0404, $02EE
    dc.w $0EEE, $0CCC, $0888, $0444, $00E0, $0080, $000E, $0000
Pal_CPZ:
    dc.w $0000, $0E80, $0A40, $0620, $0E0E, $0A0A, $0606, $0EE0
    dc.w $0EEE, $0CCC, $0888, $0444, $00EE, $008E, $000E, $0000
Pal_MGZ:dc.w $0000, $06C8, $0486, $0264, $08AC, $068A, $0468, $0ACE
dc.w $0EEE, $0CCC, $0888, $0444, $00EE, $008E, $000E, $0000
Pal_FBZ:
dc.w $0000, $0668, $0446, $0224, $00AE, $006C, $0248, $0ACE
dc.w $0EEE, $0CCC, $0888, $0444, $00EE, $008E, $000E, $0000
Art_GHZ_Floor:
dc.l $11111111, $11221122, $22222222, $23322332, $44445555, $44445555, $44445555, $44445555
dc.l $55554444, $55554444, $55554444, $55554444, $44445555, $44445555, $44445555, $44445555
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
Art_SYZ_Floor:
dc.l $11111111, $17777771, $17111171, $17122171, $55555555, $56666665, $56555565, $56577565
dc.l $56577565, $56555565, $56666665, $55555555, $44444444, $45555554, $45444454, $44444444
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
Art_CPZ_Floor:
dc.l $77117711, $71177117, $11771177, $17711771, $22222222, $23333332, $23111132, $23111132
dc.l $23111132, $23111132, $23333332, $22222222, $33333333, $32222223, $32222223, $33333333
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
Art_MGZ_Floor:
dc.l $11111111, $12222221, $22333322, $23111132, $55555555, $56666665, $56777765, $56755765
dc.l $56755765, $56777765, $56666665, $55555555, $66666666, $67777776, $67777776, $66666666
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
Art_FBZ_Floor:
dc.l $44444444, $45555554, $45444454, $44444444, $11111111, $18111181, $11122111, $11233211
dc.l $11233211, $11122111, $18111181, $11111111, $22222222, $23333332, $23333332, $22222222
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
; ===========================================================================
; Sonic 2 Palette, Mappings & Tiles
; ===========================================================================
Pal_Sonic:
dc.w $0000, $0EEE, $0820, $0A40, $0E60, $0E82, $00AE, $008C
dc.w $068E, $046C, $022A, $0008, $00EE, $008E, $000E, $0444
Map_Sonic:
dc.w Map_Sonic_Stand - Map_Sonic
dc.w Map_Sonic_Roll - Map_Sonic
dc.w Map_Sonic_Insta - Map_Sonic
Map_Sonic_Stand:
dc.w 1
dc.b $F0, $0B
dc.w $0001
dc.w $FFF4
Map_Sonic_Roll:
dc.w 1
dc.b $F4, $0A
dc.w $000D
dc.w $FFF4
Map_Sonic_Insta:
dc.w 2
dc.b $F0, $0F
dc.w $0016
dc.w $FFF0
dc.b $F4, $0A
dc.w $000D
dc.w $FFF4
Art_Sonic:
dc.l $00000000, $00000044, $00000444, $00004434, $00044334, $00443344, $04433444, $04334444
dc.l $00000000, $44440000, $44444400, $43344440, $43334444, $44334444, $44444444, $44444444
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $44444444, $44444444, $04444444, $00444444, $00044444, $04444444, $00444444, $00004444
dc.l $44444111, $44441111, $44441121, $44441121, $44441111, $44448888, $44488888, $44488888
dc.l $00001100, $00001110, $00001210, $00001210, $00001110, $00008880, $00008888, $00008888
dc.l $00000000, $00000011, $00000111, $00000111, $00000011, $00000000, $00000000, $00000000
dc.l $00448888, $04488888, $04488888, $04488888, $04448888, $00444444, $00044444, $00004444
dc.l $00008880, $00008811, $00008111, $00008111, $00000110, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000EEE, $000EE11E, $00EE11EE, $0EEEEEEE, $01111111
dc.l $00044044, $00044044, $00044044, $00EEE0EE, $0EE11EEE, $0EE11EEE, $0EEEEEEE, $01111111
dc.l $00000000, $00000000, $00000000, $E0000000, $EE000000, $EE000000, $EEE00000, $11100000
dc.l $00000004, $00000444, $00004434, $00044334, $00443344, $04433444, $04334444, $44344444
dc.l $44444444, $44444444, $44334444, $43333444, $44334444, $44444444, $44444444, $44444444
dc.l $40000000, $44400000, $43440000, $43344000, $44334400, $44433440, $44443340, $44444344
dc.l $44344444, $44334444, $44433444, $44443344, $44433444, $44334444, $44344444, $44444444
dc.l $44444444, $44444444, $44444444, $44444444, $44444444, $44444444, $44444444, $44444444
dc.l $44444344, $44443344, $44433444, $44334444, $44433444, $44443344, $44444344, $44444444
dc.l $44344444, $04334444, $04433444, $00443344, $00044334, $00004434, $00000444, $00000004
dc.l $44444444, $44444444, $44444444, $44334444, $43333444, $44334444, $44444444, $44444444
dc.l $44444344, $44443340, $44433440, $44334400, $43344000, $43440000, $44400000, $40000000
dc.l $00000001, $00000111, $00001100, $00011000, $00110000, $01100000, $01000000, $11000000
dc.l $11111111, $11111111, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $11111111, $11111111, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $10000000, $11100000, $00110000, $00011000, $00001100, $00000110, $00000010, $00000011
dc.l $11000000, $10000000, $10000000, $10000000, $10000000, $10000000, $10000000, $10000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000011, $00000001, $00000001, $00000001, $00000001, $00000001, $00000001, $00000001
dc.l $10000000, $10000000, $10000000, $10000000, $10000000, $10000000, $10000000, $11000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $00000000
dc.l $00000001, $00000001, $00000001, $00000001, $00000001, $00000001, $00000001, $00000011
dc.l $11000000, $01000000, $01100000, $00110000, $00011000, $00001100, $00000111, $00000001
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $11111111, $11111111
dc.l $00000000, $00000000, $00000000, $00000000, $00000000, $00000000, $11111111, $11111111
dc.l $00000011, $00000010, $00000110, $00001100, $00011000, $00110000, $11100000, $10000000
Art_Sonic_End:
; ===========================================================================
; Interrupt Handlers
; ===========================================================================
VBlank:
clr.b   (VBlank_Flag).l
rte
HBlank:
rte
ErrorTrap:
bra.s   ErrorTrap
EndOfROM:
end
