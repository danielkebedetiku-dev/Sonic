; ===========================================================================
; Sonic Physics & Sprite Renderer (S2/S3K Hybrid)
; ===========================================================================
Init_Sonic:
	move.w	#160,(Sonic_X).l	; Center screen X
	move.w	#160,(Sonic_Y).l	; Floor level Y
	clr.w	(Sonic_XVel).l
	clr.w	(Sonic_YVel).l
	clr.b	(Sonic_Air).l
	clr.b	(Sonic_Flip).l
	clr.b	(Sonic_DoubleJump).l
	clr.b	(Insta_Timer).l
	rts

Update_Sonic:
	move.b	(Joypad_Held).l,d0
	move.b	(Joypad_Press).l,d1

	; --- Horizontal Movement (Left / Right) ---
	move.w	(Sonic_XVel).l,d2
	btst	#2,d0			; Left pressed?
	beq.s	.not_left
	move.b	#1,(Sonic_Flip).l	; Face left
	subi.w	#$0018,d2		; Accelerate left
	cmpi.w	#-$0600,d2		; Top speed
	bge.s	.not_left
	move.w	#-$0600,d2
.not_left:
	btst	#3,d0			; Right pressed?
	beq.s	.not_right
	clr.b	(Sonic_Flip).l		; Face right
	addi.w	#$0018,d2		; Accelerate right
	cmpi.w	#$0600,d2		; Top speed
	ble.s	.not_right
	move.w	#$0600,d2
.not_right:
	; Apply friction when no direction held
	andi.b	#$0C,d0
	bne.s	.apply_x
	tst.w	d2
	beq.s	.apply_x
	bmi.s	.fric_left
	subi.w	#$0010,d2
	bpl.s	.apply_x
	moveq	#0,d2
	bra.s	.apply_x
.fric_left:
	addi.w	#$0010,d2
	bmi.s	.apply_x
	moveq	#0,d2
.apply_x:
	move.w	d2,(Sonic_XVel).l
	asr.w	#8,d2			; Convert 8.8 fixed point to pixels
	add.w	d2,(Sonic_X).l

	; Keep inside screen bounds (24 - 296)
	cmpi.w	#24,(Sonic_X).l
	bge.s	.check_right_edge
	move.w	#24,(Sonic_X).l
	clr.w	(Sonic_XVel).l
.check_right_edge:
	cmpi.w	#296,(Sonic_X).l
	ble.s	.check_jump
	move.w	#296,(Sonic_X).l
	clr.w	(Sonic_XVel).l

	; --- Jump & Insta-Shield Logic ---
.check_jump:
	andi.b	#$70,d1			; A, B, or C newly pressed?
	beq.s	.gravity
	tst.b	(Sonic_Air).l		; Already in air?
	bne.s	.try_instashield
	; Ground Jump!
	move.w	#-$0680,(Sonic_YVel).l	; Sonic jump force
	move.b	#1,(Sonic_Air).l
	clr.b	(Sonic_DoubleJump).l
	bra.s	.gravity

.try_instashield:
	tst.b	(Sonic_DoubleJump).l	; Already used Insta-Shield?
	bne.s	.gravity
	move.b	#1,(Sonic_DoubleJump).l
	move.b	#7,(Insta_Timer).l	; Active for 7 frames

	; --- Gravity & Floor Collision ---
.gravity:
	tst.b	(Sonic_Air).l
	beq.s	.update_timers
	move.w	(Sonic_YVel).l,d2
	addi.w	#$0038,d2		; Sonic gravity ($38)
	move.w	d2,(Sonic_YVel).l
	asr.w	#8,d2
	add.w	d2,(Sonic_Y).l

	; Check test floor at Y = 160
	cmpi.w	#160,(Sonic_Y).l
	blt.s	.update_timers
	move.w	#160,(Sonic_Y).l
	clr.w	(Sonic_YVel).l
	clr.b	(Sonic_Air).l
	clr.b	(Sonic_DoubleJump).l

.update_timers:
	tst.b	(Insta_Timer).l
	beq.s	.done
	subq.b	#1,(Insta_Timer).l
.done:
	rts

; ===========================================================================
; Render Sonic to VDP Sprite Table ($DC00)
; ===========================================================================
Draw_Sonic:
	lea	($C00004).l,a6		; VDP Control
	lea	($C00000).l,a5		; VDP Data
	move.l	#$5C000003,(a6)		; Write to VRAM $DC00 (Sprite Table)

	; Choose Mapping Frame (0=Stand, 1=Ball, 2=Insta-Shield)
	moveq	#0,d0			; Frame 0: Stand
	tst.b	(Sonic_Air).l
	beq.s	.got_frame
	moveq	#1,d0			; Frame 1: Ball
	tst.b	(Insta_Timer).l
	beq.s	.got_frame
	moveq	#2,d0			; Frame 2: Insta-Shield
.got_frame:
	lea	(Map_Sonic).l,a0
	add.w	d0,d0
	adda.w	(a0,d0.w),a0		; A0 = Pointer to frame pieces

	move.w	(a0)+,d7		; Number of sprite pieces
	subq.w	#1,d7
	moveq	#1,d6			; Link index (1, 2, ...)

.piece_loop:
	; 1. Y Position (Screen Y + 128 + offset)
	move.b	(a0)+,d0
	ext.w	d0
	add.w	(Sonic_Y).l,d0
	addi.w	#128,d0
	move.w	d0,(a5)

	; 2. Size & Link
	move.b	(a0)+,d0
	lsl.w	#8,d0
	tst.w	d7
	beq.s	.last_link
	or.b	d6,d0
	addq.b	#1,d6
.last_link:
	move.w	d0,(a5)

	; 3. Tile Attributes + Horizontal Flip
	move.w	(a0)+,d0
	tst.b	(Sonic_Flip).l
	beq.s	.no_flip
	bset	#11,d0			; Set H-Flip bit in VDP attribute
.no_flip:
	move.w	d0,(a5)

	; 4. X Position (Screen X + 128 + offset)
	move.w	(a0)+,d0
	tst.b	(Sonic_Flip).l
	beq.s	.normal_x
	neg.w	d0
	subi.w	#24,d0			; Adjust X offset when flipped
.normal_x:
	add.w	(Sonic_X).l,d0
	addi.w	#128,d0
	move.w	d0,(a5)

	dbf	d7,.piece_loop
	rts
