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
    dc.b "SEGA MEGA DRIVE " ; Console name (16 bytes)
    dc.b "(C)SEGA 2026.DEC" ; Copyright & date (16 bytes)
    dc.b "SONIC HYBRID ENGINE                             " ; Domestic title (48 bytes)
    dc.b "SONIC HYBRID ENGINE                             " ; International title (48 bytes)
    dc.b "GM 00000000-00"   ; Serial number (14 bytes)
    dc.w $0000              ; Checksum
    dc.b "J               " ; Controller support (16 bytes)
    dc.l $00000000          ; ROM Start
    dc.l EndOfROM-1         ; ROM End
    dc.l $00FF0000          ; RAM Start
    dc.l $00FFFFFF          ; RAM End
    dc.b "            "     ; SRAM (12 bytes)
    dc.b "            "     ; Modem (12 bytes)
    dc.b "                                        " ; Notes (40 bytes)
    dc.b "JUE             " ; Regions: Japan, USA, Europe (16 bytes)

; ===========================================================================
; Work RAM Definitions ($FF0000 - $FFFFFF)
; ===========================================================================
    phase $00FF0000
RAM_Start:
VBlank_Flag:      ds.b 1    ; Set to 1 when VBlank occurs
                  ds.b 1    ; Padding
Joypad_Held:      ds.b 1    ; Controller 1 held buttons (SACBRLDU)
Joypad_Press:     ds.b 1    ; Controller 1 newly pressed buttons
Frame_Counter:    ds.l 1    ; Global frame counter (60 fps)
Current_Zone:     ds.b 1    ; 0=GHZ, 1=SYZ, 2=CPZ, 3=MGZ, 4=FBZ
Current_Act:      ds.b 1    ; Act 0, 1, or 2

; Sonic Variables
Sonic_X:          ds.w 1    ; X position in pixels
Sonic_Y:          ds.w 1    ; Y position in pixels
Sonic_XVel:       ds.w 1    ; X velocity (8.8 fixed point)
Sonic_YVel:       ds.w 1    ; Y velocity (8.8 fixed point)
Sonic_Air:        ds.b 1    ; 1 = Airborne
Sonic_Flip:       ds.b 1    ; 1 = Facing Left
Sonic_DoubleJump: ds.b 1    ; 1 = Insta-Shield used in this jump
Insta_Timer:      ds.b 1    ; Frames remaining for Insta-Shield
RAM_End:
    dephase

; ===========================================================================
; Entry Point & Hardware Initialization
; ===========================================================================
EntryPoint:
    move    #$2700,sr       ; Disable interrupts during init

    ; Handle TMSS
    move.b  ($A10001).l,d0
    andi.b  #$0F,d0
    beq.s   .skip_tmss
    move.l  #$53454741,($A14000).l
.skip_tmss:

    ; Initialize Controller Ports
    move.b  #$40,($A10009).l
    move.b  #$40,($A1000B).l

    ; Clear Work RAM
    lea     ($FF0000).l,a0
    move.w  #$3FFF,d0
    moveq   #0,d1
.clear_ram:
    move.l  d1,(a0)+
    dbf     d0,.clear_ram

    ; Setup VDP
    lea     ($C00004).l,a6
    lea     ($C00000).l,a5

    move.w  #$8004,(a6)
    move.w  #$8164,(a6)
    move.w  #$8230,(a6)
    move.w  #$833C,(a6)
    move.w  #$8407,(a6)
    move.w  #$856E,(a6)     ; Sprite table at $DC00
    move.w  #$8700,(a6)     ; Background = Palette 0, Color 0
    move.w  #$8B00,(a6)
    move.w  #$8C81,(a6)
    move.w  #$8D37,(a6)
    move.w  #$8F02,(a6)
    move.w  #$9001,(a6)

    ; Clear VRAM
    move.l  #$40000000,(a6)
    move.w  #$3FFF,d0
.clear_vram:
    move.l  d1,(a5)
    dbf     d0,.clear_vram

    ; Load Sonic Palette into CRAM Palette 0
    lea     (Pal_Sonic).l,a0
    move.l  #$C0000000,(a6)
    moveq   #15,d0
.load_pal:
    move.w  (a0)+,(a5)
    dbf     d0,.load_pal

    ; Load Sonic Tiles into VRAM starting at Tile $0001 ($0020)
    lea     (Art_Sonic).l,a0
    move.l  #$40200000,(a6)
    move.w  #((Art_Sonic_End-Art_Sonic)/4)-1,d0
.load_art:
    move.l  (a0)+,(a5)
    dbf     d0,.load_art

    bsr.w   Init_Sonic
    bsr.w   Load_Current_Zone
    move    #$2300,sr

; ===========================================================================
; Main Game Loop (60 fps)
; ===========================================================================
MainLoop:
    bsr.s   Wait_VBlank
    bsr.s   Read_Joypad
    addq.l  #1,(Frame_Counter).l

    bsr.w   Update_Sonic
    bsr.w   Draw_Sonic

    ; Switch Zone when Start is pressed
    btst    #7,(Joypad_Press).l
    beq.s   .no_zone_switch
    addq.b  #1,(Current_Zone).l
    cmpi.b  #5,(Current_Zone).l
    blt.s   .load_next
    clr.b   (Current_Zone).l
.load_next:
    bsr.w   Load_Current_Zone
.no_zone_switch:

    bra.s   MainLoop

; ===========================================================================
; Wait for Vertical Blank
; ===========================================================================
Wait_VBlank:
    move.b  #1,(VBlank_Flag).l
.wait:
    tst.b   (VBlank_Flag).l
    bne.s   .wait
    rts

; ===========================================================================
; Read Controller 1
; ===========================================================================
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
; Included Engine & Zone Modules
; ===========================================================================
    include "engine/sonic.asm"
    include "engine/sonic_sprites.asm"
    include "zones/zones.asm"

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
