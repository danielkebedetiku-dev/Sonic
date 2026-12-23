	cpu 68000
	padding off
	supmode on

; ===========================================================================
; Vector Table ($000000 - $0000FF)
; ===========================================================================
	dc.l $00FFFFFE		; Initial Stack Pointer
	dc.l EntryPoint		; Start address (Reset)
	dc.l ErrorTrap		; Bus Error
	dc.l ErrorTrap		; Address Error
	dc.l ErrorTrap		; Illegal Instruction
	dc.l ErrorTrap		; Zero Divide
	dc.l ErrorTrap		; CHK Instruction
	dc.l ErrorTrap		; TRAPV Instruction
	dc.l ErrorTrap		; Privilege Violation
	dc.l ErrorTrap		; Trace
	dc.l ErrorTrap		; Line 1010 Emulator
	dc.l ErrorTrap		; Line 1111 Emulator
	rept 16
	dc.l ErrorTrap		; Reserved vectors
	endm
	dc.l HBlank		; Horizontal Interrupt (H-Int)
	dc.l ErrorTrap		; Level 5 Interrupt
	dc.l VBlank		; Vertical Interrupt (V-Int)
	dc.l ErrorTrap		; Level 7 Interrupt
	rept 32
	dc.l ErrorTrap		; TRAP #0 - #15 & others
	endm

; ===========================================================================
; Sega Mega Drive ROM Header ($000100 - $0001FF)
; ===========================================================================
	dc.b "SEGA MEGA DRIVE "	; Console name (16 bytes)
	dc.b "(C)SEGA 2026.DEC"	; Copyright & date (16 bytes)
	dc.b "SONIC HYBRID ENGINE                             " ; Domestic title (48 bytes)
	dc.b "SONIC HYBRID ENGINE                             " ; International title (48 bytes)
	dc.b "GM 00000000-00"	; Serial number (14 bytes)
	dc.w $0000		; Checksum
	dc.b "J               "	; Controller support (16 bytes)
	dc.l $00000000		; ROM Start
	dc.l EndOfROM-1		; ROM End
	dc.l $00FF0000		; RAM Start
	dc.l $00FFFFFF		; RAM End
	dc.b "            "	; SRAM (12 bytes)
	dc.b "            "	; Modem (12 bytes)
	dc.b "                                        " ; Notes (40 bytes)
	dc.b "JUE             "	; Regions: Japan, USA, Europe (16 bytes)

; ===========================================================================
; Work RAM Definitions ($FF0000 - $FFFFFF)
; ===========================================================================
	phase $00FF0000
RAM_Start:
VBlank_Flag:	ds.b 1		; Set to 1 when VBlank occurs
		ds.b 1		; Padding for even alignment
Joypad_Held:	ds.b 1		; Controller 1 held buttons (SACBRLDU)
Joypad_Press:	ds.b 1		; Controller 1 newly pressed buttons
Frame_Counter:	ds.l 1		; Global frame counter (60 fps)
Current_Zone:	ds.b 1		; 0=GHZ, 1=SYZ, 2=CPZ, 3=MGZ, 4=FBZ
Current_Act:	ds.b 1		; Act 0, 1, or 2
RAM_End:
	dephase

; ===========================================================================
; Entry Point & Hardware Initialization
; ===========================================================================
EntryPoint:
	move	#$2700,sr		; Disable interrupts during init

	; Handle TMSS (Trademark Security System)
	move.b	($A10001).l,d0
	andi.b	#$0F,d0
	beq.s	.skip_tmss
	move.l	#$53454741,($A14000).l	; Write 'SEGA' to TMSS register
.skip_tmss:

	; Initialize Controller Ports
	move.b	#$40,($A10009).l	; Set Port 1 control direction
	move.b	#$40,($A1000B).l	; Set Port 2 control direction

	; Clear Work RAM ($FF0000 - $FFFFFF)
	lea	($FF0000).l,a0
	move.w	#$3FFF,d0
	moveq	#0,d1
.clear_ram:
	move.l	d1,(a0)+
	dbf	d0,.clear_ram

	; Setup VDP (Video Display Processor)
	lea	($C00004).l,a6		; VDP Control Port
	lea	($C00000).l,a5		; VDP Data Port

	move.w	#$8004,(a6)		; Reg 0: H-Int off, 9-bit color on
	move.w	#$8164,(a6)		; Reg 1: Display on, V-Int on, DMA on
	move.w	#$8230,(a6)		; Reg 2: Plane A nametable = $C000
	move.w	#$833C,(a6)		; Reg 3: Window nametable = $F000
	move.w	#$8407,(a6)		; Reg 4: Plane B nametable = $E000
	move.w	#$856E,(a6)		; Reg 5: Sprite attribute table = $DC00
	move.w	#$8700,(a6)		; Reg 7: Background color = Palette 0, Color 0
	move.w	#$8B00,(a6)		; Reg 11: Full screen scroll
	move.w	#$8C81,(a6)		; Reg 12: 40-cell width (320px)
	move.w	#$8D37,(a6)		; Reg 13: H-Scroll table = $DC00
	move.w	#$8F02,(a6)		; Reg 15: Auto-increment = 2 bytes
	move.w	#$9001,(a6)		; Reg 16: Scroll size 64x32 tiles

	; Clear VRAM
	move.l	#$40000000,(a6)
	move.w	#$3FFF,d0
.clear_vram:
	move.l	d1,(a5)
	dbf	d0,.clear_vram

	; Load Sonic Blue background color into CRAM (Color 0)
	move.l	#$C0000000,(a6)		; Write to CRAM address 0
	move.w	#$0E40,(a5)		; Mega Drive BGR color: Sonic Blue

	move	#$2300,sr		; Enable interrupts

; ===========================================================================
; Main Game Loop (Runs 60 times per second)
; ===========================================================================
MainLoop:
	bsr.s	Wait_VBlank		; Wait for screen refresh
	bsr.s	Read_Joypad		; Update controller inputs
	addq.l	#1,(Frame_Counter).l	; Increment frame timer

	; --- Future Engine Hooks ---
	; bsr.w	Run_Objects		; Sonic, Insta-Shield, Badniks
	; bsr.w	Update_Camera		; Scroll level planes
	; ---------------------------

	bra.s	MainLoop

; ===========================================================================
; Wait for Vertical Blank (60Hz Sync)
; ===========================================================================
Wait_VBlank:
	move.b	#1,(VBlank_Flag).l
.wait:
	tst.b	(VBlank_Flag).l
	bne.s	.wait
	rts

; ===========================================================================
; Read Controller 1 (Standard 3-Button Format: SACBRLDU)
; ===========================================================================
Read_Joypad:
	lea	($A10003).l,a0		; Controller 1 Data Port
	move.b	#$40,(a0)		; TH = 1
	nop
	nop
	move.b	(a0),d0			; Read CBRLDU
	andi.b	#$3F,d0

	move.b	#$00,(a0)		; TH = 0
	nop
	nop
	move.b	(a0),d1			; Read SA00DU
	andi.b	#$30,d1
	lsl.b	#2,d1			; Shift SA to bits 7 and 6
	or.b	d1,d0			; Combine into SACBRLDU
	not.b	d0			; Invert (1 = pressed)

	move.b	(Joypad_Held).l,d1
	eor.b	d0,d1			; Detect changed buttons
	move.b	d0,(Joypad_Held).l	; Store held buttons
	and.b	d0,d1			; Keep only newly pressed buttons
	move.b	d1,(Joypad_Press).l	; Store pressed buttons
	rts

; ===========================================================================
; Interrupt Handlers
; ===========================================================================
VBlank:
	clr.b	(VBlank_Flag).l		; Clear flag so MainLoop continues
	rte

HBlank:
	rte

ErrorTrap:
	bra.s	ErrorTrap

; ===========================================================================
; End of ROM Marker
; ===========================================================================
EndOfROM:
	end
