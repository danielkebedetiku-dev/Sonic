	cpu 68000
	padding off

; ===========================================================================
; Vektor-tabell ($000000 - $0000FF)
; ===========================================================================
	dc.l $00FFFFFE		; Initial Stack Pointer
	dc.l EntryPoint		; Startadress (Reset)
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
	dcb.l 16, ErrorTrap	; Reserverade vektorer
	dc.l HBlank		; Horizontal Interrupt (H-Int)
	dc.l ErrorTrap		; Level 5 Interrupt
	dc.l VBlank		; Vertical Interrupt (V-Int)
	dc.l ErrorTrap		; Level 7 Interrupt
	dcb.l 32, ErrorTrap	; TRAP #0 - #15 & övriga

; ===========================================================================
; Sega Mega Drive ROM Header ($000100 - $0001FF)
; ===========================================================================
	dc.b "SEGA MEGA DRIVE "	; Konsolnamn (16 bytes)
	dc.b "(C)SEGA 2026.DEC"	; Copyright & datum (16 bytes)
	dc.b "SONIC HYBRID ENGINE                             " ; Inhemsk titel (48 bytes)
	dc.b "SONIC HYBRID ENGINE                             " ; Internationell titel (48 bytes)
	dc.b "GM 00000000-00"	; Serienummer (14 bytes)
	dc.w $0000		; Checksum
	dc.b "J               "	; Kontrollerstöd (16 bytes)
	dc.l $00000000		; ROM Start
	dc.l EndOfROM-1		; ROM Slut
	dc.l $00FF0000		; RAM Start
	dc.l $00FFFFFF		; RAM Slut
	dc.b "            "	; SRAM (12 bytes)
	dc.b "            "	; Modem (12 bytes)
	dc.b "                                        " ; Anteckningar (40 bytes)
	dc.b "JUE             "	; Regioner: Japan, USA, Europa (16 bytes)

; ===========================================================================
; Startkod & Hårdvaruinitiering
; ===========================================================================
EntryPoint:
	move	#$2700,sr		; Stäng av interrupts under initiering

	; Hantera TMSS (Trademark Security System)
	move.b	($A10001).l,d0
	andi.b	#$0F,d0
	beq.s	.skip_tmss
	move.l	#'SEGA',($A14000).l
.skip_tmss:

	; Rensa arbets-RAM ($FF0000 - $FFFFFF)
	lea	($FF0000).l,a0
	move.w	#$3FFF,d0
	moveq	#0,d1
.clear_ram:
	move.l	d1,(a0)+
	dbf	d0,.clear_ram

	; Ställ in VDP (Grafikchip)
	lea	($C00004).l,a6		; VDP Control Port
	lea	($C00000).l,a5		; VDP Data Port

	move.w	#$8004,(a6)		; Register 0: H-Int av, 9-bit färg på
	move.w	#$8164,(a6)		; Register 1: Display på, V-Int på, DMA på
	move.w	#$8230,(a6)		; Register 2: Plane A nametable = $C000
	move.w	#$8407,(a6)		; Register 4: Plane B nametable = $E000
	move.w	#$8700,(a6)		; Register 7: Bakgrundsfärg = Palett 0, Färg 0
	move.w	#$8B00,(a6)		; Register 11: Fullskärmsskrollning
	move.w	#$8C81,(a6)		; Register 12: 40-cellers bredd (320px)
	move.w	#$8F02,(a6)		; Register 15: Auto-increment = 2 bytes

	; Ladda in en blå bakgrundsfärg i CRAM (Färg 0)
	move.l	#$C0000000,(a6)		; Skriv till CRAM adress 0
	move.w	#$0E40,(a5)		; Mega Drive-färg: Klarblå (BGR format)

	move	#$2300,sr		; Aktivera interrupts igen

; ===========================================================================
; Huvudloop (Körs 60 ggr/sekund)
; ===========================================================================
MainLoop:
	stop	#$2300			; Vänta på nästa VBlank (skärmuppdatering)
	bra.s	MainLoop

; ===========================================================================
; Interrupt-hanterare
; ===========================================================================
VBlank:
	rte

HBlank:
	rte

ErrorTrap:
	bra.s	ErrorTrap

EndOfROM:
	end
