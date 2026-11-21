;======================================================================
;	MXDIAG: MEMEXT DIAGNOSTIC FOR THE SHARP MZ-800 (PEHU, LUFTNER)
;======================================================================
;
; MZF PROGRAM LOADED AT $2000 (UNICARD MANAGER), RUNS IN MZ-700 MODE AND
; SHOWS THE RESULTS ON THE TEXT SCREEN.  IT DESTROYS THE MEMEXT CONTENTS
; AND STOPS AT THE END (RESET TO GET BACK).
;
; THE CODE, ITS DATA AND STACK LIVE IN CPU PAGE 2 ($2000-$2FFF), WHICH
; IS FIRST MAPPED TO A KNOWN BANK (K: PEHU 8K BANK 1, LUFTNER 4K BANK 2)
; BY COPYING ITSELF THERE.  CPU PAGE 4 ($4000) IS THE WINDOW TO ANY BANK.
;
;  A: BANK IDENTITY.  BANK B GETS B, NOT B AT ITS OFFSETS 0, 1 (THE
;     ORIGINAL BYTES ARE SAVED AND RESTORED).  A BANK THAT READS BACK
;     SOMETHING ELSE ALIASES ANOTHER BANK (OR DOES NOT EXIST).
;  B: PAGE DECODING.  EACH CPU PAGE (NOT 2, 4, D-F) IS MAPPED ALONE TO A
;     TEST BANK, A BYTE WRITTEN THROUGH THE WINDOW MUST BE READ THROUGH
;     THE PAGE AND VICE VERSA.
;  D: THE MAPPING OF THE ROMWBW LOADER WHILE IT LOADS 32K BANK 1 (LUFTNER
;     ONLY): PAGES 0-7 TO 4K BANKS 8-15, PAGES 8-C TO BANKS $78-$7C, ALL
;     AT ONCE.  EACH PAGE GETS ITS OWN 256 BYTE PATTERN, THEN ALL ARE
;     VERIFIED.
;  C: DATA.  EVERY BANK (BUT K) IS FILLED WITH A PATTERN DEPENDING ON THE
;     ADDRESS AND THE BANK NUMBER, THEN ALL BANKS ARE VERIFIED (FINDS BAD
;     DATA OR ADDRESS LINES AND ALIASED BANKS).
;  F: LUFTNER FLASH: FIRST BYTES OF BANKS $80 AND $FF.
;
; BUILD: TASM -T80 -G3 MXDIAG.ASM MXDIAG.MZF MXDIAG.LST
;
;======================================================================
;
MX_PORT		.EQU	$E7		; MEMEXT PAGE MAPPING PORT
GDG_DMD		.EQU	$CE		; GDG DISPLAY MODE
;
TXT_VRAM	.EQU	$D000		; MZ-700 MODE TEXT SCREEN
TXT_ATTR	.EQU	$D800		; ... AND ITS ATTRIBUTES
TXT_COLS	.EQU	40
TXT_ROWS	.EQU	25
;
COM_BANK	.EQU	15		; FOR MZCOMMON.ASM (MX_TOCOM, NOT USED)
MAIN_LOC	.EQU	$C000		; FOR MZCOMMON.ASM (MX_TOCOM, NOT USED)
;
ORG_ADDR	.EQU	$2000		; LOAD AND RUN ADDRESS (CPU PAGE 2)
WIN		.EQU	$4000		; WINDOW (CPU PAGE 4)
STACK_TOP	.EQU	$3000		; STACK AT THE TOP OF PAGE 2
;
;======================================================================
; MZF HEADER (128 BYTES)
;======================================================================
;
	.ORG	ORG_ADDR - 128
;
	.DB	$01			; OBJECT FILE
	.DB	"MXDIAG", $0D		; NAME, CR TERMINATED
	.FILL	17 - 7, $0D		; ... 17 BYTES
	.DW	PRG_END - PRG_START	; SIZE
	.DW	PRG_START		; LOAD ADDRESS
	.DW	PRG_START		; EXECUTION ADDRESS
	.FILL	104, 0			; COMMENT
;
;======================================================================
; PROGRAM
;======================================================================
;
PRG_START:
	JP	MAIN			; OFFSETS 0, 1 OF BANK K GET TEST IDS
	.FILL	13, 0
;
MAIN:
	DI
	LD	SP,STACK_TOP
	LD	A,$08			; MZ-700 MODE
	OUT	(GDG_DMD),A
	OUT	($E4),A			; POWER-ON MEMORY MAP
	CALL	CLS
	LD	HL,STR_TITLE
	CALL	PRTLN
;
	CALL	MX_DETECT		; A := 0 PEHU, 1 LUFTNER, $FF NONE
	LD	(MX_TYPE),A
	INC	A
	JR	NZ,MAIN1
	LD	HL,STR_NOMX
	JP	FAIL
MAIN1:
	LD	HL,STR_PEHU		; REPORT TYPE
	LD	A,(MX_TYPE)
	OR	A
	JR	Z,MAIN2
	LD	HL,STR_LUFT
MAIN2:
	CALL	PRTLN
;
	; PARAMETERS OF THE TYPE
	LD	A,(MX_TYPE)
	OR	A
	JR	NZ,MAIN3
	LD	A,64			; PEHU: 64 BANKS OF 8K
	LD	(NB),A
	LD	A,$60			; WINDOW $4000-$5FFF
	LD	(WEND),A
	LD	A,1			; PAGE 2 = 8K BANK 1
	LD	(KBANK),A
	LD	HL,$2000		; COPY $2000-$3FFF
	LD	(CPYLEN),HL
	LD	A,2			; IDENTITY OF THE WINDOW
	LD	(WIDENT),A
	JR	MAIN4
MAIN3:
	LD	A,128			; LUFTNER: 128 BANKS OF 4K
	LD	(NB),A
	LD	A,$50			; WINDOW $4000-$4FFF
	LD	(WEND),A
	LD	A,2			; PAGE 2 = 4K BANK 2
	LD	(KBANK),A
	LD	HL,$1000		; COPY $2000-$2FFF
	LD	(CPYLEN),HL
	LD	A,4			; IDENTITY OF THE WINDOW
	LD	(WIDENT),A
MAIN4:
	CALL	REMAP2			; OUR PAGE TO BANK K
	OUT	($E0),A			; RAM AT $0000-$0FFF (FOR TEST B, D)
;
	CALL	TEST_A
	CALL	TEST_B
	CALL	TEST_D
	CALL	TEST_C
	CALL	TEST_F
;
	LD	HL,STR_DONE
	CALL	PRTLN
	DI
STOP:	HALT
	JR	STOP
;
;----------------------------------------------------------------------
; MAP BANK A INTO THE WINDOW.  ONLY BC DESTROYED.
;----------------------------------------------------------------------
;
MAPW:
	LD	BC,WIN | MX_PORT
	OUT	(C),A
	RET
;
;----------------------------------------------------------------------
; COPY OUR PAGE INTO BANK K AND MAP IT THERE (SAME BYTES, SO THE CODE
; GOES ON).  THE STACK IS COPIED TOO.
;----------------------------------------------------------------------
;
REMAP2:
	LD	A,(KBANK)
	CALL	MAPW
	LD	HL,ORG_ADDR
	LD	DE,WIN
	LD	BC,(CPYLEN)
	LDIR
	LD	BC,ORG_ADDR | MX_PORT
	LD	A,(KBANK)
	OUT	(C),A
	LD	A,(WIDENT)		; WINDOW BACK TO IDENTITY
	JP	MAPW
;
;----------------------------------------------------------------------
; GRID HELPER: PRINT A, NEW LINE AFTER EVERY 32 BANKS (E = BANK)
;----------------------------------------------------------------------
;
GRIDC:
	CALL	PUTC
	LD	A,E
	AND	$1F
	CP	$1F
	RET	NZ
	PUSH	DE
	PUSH	HL
	CALL	NEWLINE
	POP	HL
	POP	DE
	RET
;
;----------------------------------------------------------------------
; PRINT " ERR=" ERRCNT, AND IF ANY " B=" FIRST BANK
;----------------------------------------------------------------------
;
PRTERR:
	LD	HL,STR_ERR
	CALL	PRT
	LD	A,(ERRCNT)
	CALL	PRTHEX
	LD	A,(ERRCNT)
	OR	A
	RET	Z
	LD	HL,STR_B
	CALL	PRT
	LD	A,(FBANK)
	JP	PRTHEX
;
;----------------------------------------------------------------------
; TEST A: BANK IDENTITY
;----------------------------------------------------------------------
;
TEST_A:
	LD	HL,STR_TA
	CALL	PRTLN
	XOR	A
	LD	(ERRCNT),A
	; SAVE THE BYTES AND WRITE THE IDS
	LD	HL,SAVE
	LD	E,0
TA1:
	LD	A,E
	CALL	MAPW
	LD	A,(WIN)
	LD	(HL),A
	INC	HL
	LD	A,(WIN + 1)
	LD	(HL),A
	INC	HL
	LD	A,E
	LD	(WIN),A
	CPL
	LD	(WIN + 1),A
	INC	E
	LD	A,(NB)
	CP	E
	JR	NZ,TA1
	; VERIFY
	LD	E,0
TA2:
	LD	A,E
	CALL	MAPW
	LD	A,(WIN)
	CP	E
	JR	NZ,TA3
	LD	A,(WIN + 1)
	CPL
	CP	E
	JR	NZ,TA3
	LD	A,'.'
	JR	TA5
TA3:
	LD	A,(ERRCNT)		; FIRST 8 ERRORS: BANK AND WHAT IT READS
	CP	8
	JR	NC,TA4
	ADD	A,A
	LD	L,A
	LD	H,0
	LD	BC,FLIST
	ADD	HL,BC
	LD	(HL),E
	INC	HL
	LD	A,(WIN)
	LD	(HL),A
TA4:
	LD	HL,ERRCNT
	INC	(HL)
	LD	A,'X'
TA5:
	CALL	GRIDC
	INC	E
	LD	A,(NB)
	CP	E
	JR	NZ,TA2
	; RESTORE IN REVERSE ORDER (ALIASED BANKS GET THEIR FIRST BYTES)
	LD	A,(NB)
	LD	E,A
	LD	L,A
	LD	H,0
	ADD	HL,HL
	LD	BC,SAVE
	ADD	HL,BC
TA6:
	DEC	E
	DEC	HL
	DEC	HL
	LD	A,E
	CALL	MAPW
	LD	A,(HL)
	LD	(WIN),A
	INC	HL
	LD	A,(HL)
	LD	(WIN + 1),A
	DEC	HL
	LD	A,E
	OR	A
	JR	NZ,TA6
	LD	A,(WIDENT)
	CALL	MAPW
	; SUMMARY: ERR=NN, THEN UP TO 8 PAIRS BANK=READ
	LD	A,(ERRCNT)
	LD	(AERR),A
	LD	HL,STR_ERR
	CALL	PRT
	LD	A,(ERRCNT)
	CALL	PRTHEX
	LD	A,(ERRCNT)
	OR	A
	JP	Z,NEWLINE
	CP	8
	JR	C,TA7
	LD	A,8
TA7:
	LD	D,A
	LD	HL,FLIST
TA8:
	PUSH	HL
	PUSH	DE
	CALL	NEWLINE
	POP	DE
	POP	HL
	LD	A,(HL)			; BANK
	CALL	PRTHEX
	LD	A,'='
	CALL	PUTC
	INC	HL
	LD	A,(HL)			; WHAT IT READ (ID OF THE ALIAS)
	CALL	PRTHEX
	INC	HL
	DEC	D
	JR	NZ,TA8
	JP	NEWLINE
;
;----------------------------------------------------------------------
; TEST B: PAGE DECODING, EACH PAGE ALONE
;----------------------------------------------------------------------
;
TEST_B:
	LD	HL,STR_TB
	CALL	PRT
	LD	HL,PAGES_L		; PAGE LIST OF THE TYPE
	LD	A,(MX_TYPE)
	OR	A
	JR	NZ,TB1
	LD	HL,PAGES_P
TB1:
	LD	A,(HL)			; NEXT PAGE, $FF ENDS
	CP	$FF
	JP	Z,NEWLINE
	PUSH	HL
	LD	(CPAGE),A
	CALL	PRTHEX1			; PAGE NUMBER
	; TEST BANK: LUFTNER $40 + P, PEHU $20 + P / 2
	LD	A,(CPAGE)
	LD	E,A
	LD	A,(MX_TYPE)
	OR	A
	LD	A,E
	JR	Z,TB2
	ADD	A,$40
	JR	TB3
TB2:
	SRL	A
	ADD	A,$20
TB3:
	LD	(TBANK),A
	; MARKERS: M1 = $A5 XOR P THROUGH THE WINDOW AT +$E23 (A GAP OF
	; OUR PAGE: AN ALIAS OF BANK K MUST NOT HIT THE CODE)
	CALL	MAPW
	LD	A,(CPAGE)
	XOR	$A5
	LD	($4E23),A
	LD	A,(CPAGE)		; PAGE P TO THE TEST BANK
	RLCA
	RLCA
	RLCA
	RLCA
	LD	B,A
	LD	C,MX_PORT
	LD	A,(TBANK)
	OUT	(C),A
	LD	A,B			; HL := P * $1000 + $E23
	OR	$0E
	LD	H,A
	LD	L,$23
	LD	A,(CPAGE)
	XOR	$A5
	CP	(HL)			; READ THROUGH THE PAGE
	JR	NZ,TB4
	INC	HL			; M2 = $5A XOR P THROUGH THE PAGE AT +$E24
	LD	A,(CPAGE)
	XOR	$5A
	LD	(HL),A
	LD	A,(CPAGE)
	XOR	$5A
	LD	HL,$4E24		; READ THROUGH THE WINDOW
	CP	(HL)
	JR	NZ,TB4
	LD	A,'.'
	JR	TB5
TB4:
	LD	A,'X'
TB5:
	CALL	PUTC
	LD	A,' '
	CALL	PUTC
	LD	A,(WIDENT)
	CALL	MAPW
	POP	HL
	INC	HL
	JR	TB1
;
PAGES_L	.DB	$0, $1, $3, $5, $6, $7, $8, $9, $A, $B, $C, $FF
PAGES_P	.DB	$0, $6, $8, $A, $C, $FF
;
;----------------------------------------------------------------------
; TEST D: THE ROMWBW LOADER MAPPING DURING 32K BANK 1 (LUFTNER)
;----------------------------------------------------------------------
;
TEST_D:
	LD	HL,STR_TD
	CALL	PRT
	LD	A,(MX_TYPE)
	OR	A
	JR	NZ,TD1
	LD	HL,STR_SKIP
	JP	PRTLN
TD1:
	; MAP ALL PAGES OF THE LIST
	LD	HL,PAGES_L
TD2:
	LD	A,(HL)
	CP	$FF
	JR	Z,TD4
	LD	E,A
	RLCA
	RLCA
	RLCA
	RLCA
	LD	B,A
	LD	C,MX_PORT
	LD	A,E
	CP	8
	JR	NC,TD3
	ADD	A,8			; PAGES 0-7: BANK 8 + P
	OUT	(C),A
	INC	HL
	JR	TD2
TD3:
	ADD	A,$70			; PAGES 8-C: BANK $70 + P ($78-$7C)
	OUT	(C),A
	INC	HL
	JR	TD2
TD4:
	; WRITE: PAGE P, 256 BYTES AT +$E00, BYTE = OFFSET XOR (P * $11)
	LD	HL,PAGES_L
TD5:
	LD	A,(HL)
	CP	$FF
	JR	Z,TD7
	PUSH	HL
	CALL	TD_PAT			; D := PATTERN KEY, HL := PAGE BASE
TD6:
	LD	A,L
	XOR	D
	LD	(HL),A
	INC	L
	JR	NZ,TD6
	POP	HL
	INC	HL
	JR	TD5
TD7:
	; VERIFY
	LD	HL,PAGES_L
TD8:
	LD	A,(HL)
	CP	$FF
	JR	Z,TD11
	PUSH	HL
	LD	(CPAGE),A
	CALL	PRTHEX1
	LD	A,(CPAGE)
	CALL	TD_PAT
	LD	E,'.'
TD9:
	LD	A,L
	XOR	D
	CP	(HL)
	JR	Z,TD10
	LD	E,'X'
TD10:
	INC	L
	JR	NZ,TD9
	LD	A,E
	CALL	PUTC
	LD	A,' '
	CALL	PUTC
	POP	HL
	INC	HL
	JR	TD8
TD11:
	; PAGES BACK TO IDENTITY
	LD	HL,PAGES_L
TD12:
	LD	A,(HL)
	CP	$FF
	JP	Z,NEWLINE
	LD	E,A
	RLCA
	RLCA
	RLCA
	RLCA
	LD	B,A
	LD	C,MX_PORT
	LD	A,E
	OUT	(C),A
	INC	HL
	JR	TD12
;
TD_PAT:
	; PAGE A: D := A * $11, HL := A * $1000 + $E00
	LD	E,A
	RLCA
	RLCA
	RLCA
	RLCA
	LD	H,A
	OR	E
	LD	D,A
	LD	A,H
	OR	$0E
	LD	H,A
	LD	L,0
	RET
;
;----------------------------------------------------------------------
; TEST C: DATA OF ALL BANKS (BUT K)
;----------------------------------------------------------------------
;
TEST_C:
	LD	HL,STR_TC
	LD	A,(AERR)		; ALIASED BANKS: A FILL COULD HIT OUR CODE
	OR	A
	JR	Z,TC0
	CALL	PRT
	LD	HL,STR_CSKIP
	JP	PRTLN
TC0:
	CALL	PRTLN
	XOR	A
	LD	(ERRCNT),A
	LD	A,(WEND)
	LD	D,A
	; FILL: BYTE = (L XOR BANK) + H
	LD	E,0
TC1:
	LD	A,(KBANK)
	CP	E
	JR	Z,TC3
	LD	A,E
	CALL	MAPW
	LD	HL,WIN
TC2:
	LD	A,L
	XOR	E
	ADD	A,H
	LD	(HL),A
	INC	HL
	LD	A,H
	CP	D
	JR	NZ,TC2
TC3:
	INC	E
	LD	A,(NB)
	CP	E
	JR	NZ,TC1
	; VERIFY
	LD	E,0
TC4:
	LD	A,(KBANK)
	CP	E
	LD	A,'-'
	JR	Z,TC8
	LD	A,E
	CALL	MAPW
	LD	HL,WIN
TC5:
	LD	A,L
	XOR	E
	ADD	A,H
	CP	(HL)
	JR	NZ,TC6
	INC	HL
	LD	A,H
	CP	D
	JR	NZ,TC5
	LD	A,'.'
	JR	TC8
TC6:
	LD	B,A			; EXPECTED
	LD	A,(ERRCNT)		; FIRST ERROR: BANK, ADDRESS, EXPECTED, READ
	OR	A
	JR	NZ,TC7
	LD	A,E
	LD	(FBANK),A
	LD	(FADDR),HL
	LD	A,B
	LD	(FWANT),A
	LD	A,(HL)
	LD	(FREAD),A
TC7:
	LD	HL,ERRCNT
	INC	(HL)
	LD	A,'X'
TC8:
	PUSH	DE
	CALL	GRIDC
	POP	DE
	INC	E
	LD	A,(NB)
	CP	E
	JR	NZ,TC4
	LD	A,(WIDENT)
	CALL	MAPW
	; SUMMARY
	CALL	PRTERR
	LD	A,(ERRCNT)
	OR	A
	JP	Z,NEWLINE
	LD	HL,STR_A
	CALL	PRT
	LD	A,(FADDR + 1)
	CALL	PRTHEX
	LD	A,(FADDR)
	CALL	PRTHEX
	LD	HL,STR_W
	CALL	PRT
	LD	A,(FWANT)
	CALL	PRTHEX
	LD	HL,STR_R
	CALL	PRT
	LD	A,(FREAD)
	CALL	PRTHEX
	JP	NEWLINE
;
;----------------------------------------------------------------------
; TEST F: LUFTNER FLASH, FIRST 8 BYTES OF BANKS $80 AND $FF
;----------------------------------------------------------------------
;
TEST_F:
	LD	A,(MX_TYPE)
	OR	A
	RET	Z
	LD	A,$80
	CALL	TF1
	LD	A,$FF
	CALL	TF1
	LD	A,(WIDENT)
	JP	MAPW
TF1:
	PUSH	AF
	LD	HL,STR_TF
	CALL	PRT
	POP	AF
	PUSH	AF
	CALL	PRTHEX
	LD	A,':'
	CALL	PUTC
	POP	AF
	CALL	MAPW
	LD	HL,WIN
TF2:
	LD	A,' '
	CALL	PUTC
	LD	A,(HL)
	CALL	PRTHEX
	INC	L
	LD	A,L
	CP	8
	JR	NZ,TF2
	JP	NEWLINE
;
#INCLUDE "../../../Source/MZ800/mzcommon.asm"
;
;----------------------------------------------------------------------
; STRINGS AND DATA
;----------------------------------------------------------------------
;
STR_TITLE	.DB	"MXDIAG 1 - MEMEXT TEST", 0
STR_DONE	.DB	"DONE. RESET TO EXIT", 0
STR_TA		.DB	"A: BANK ID", 0
STR_TB		.DB	"B: ", 0
STR_TD		.DB	"D: ", 0
STR_TC		.DB	"C: DATA", 0
STR_TF		.DB	"F", 0
STR_SKIP	.DB	"-", 0
STR_CSKIP	.DB	" SKIPPED (A ERR)", 0
STR_ERR		.DB	"ERR=", 0
STR_B		.DB	" B=", 0
STR_A		.DB	" A=", 0
STR_W		.DB	" W=", 0
STR_R		.DB	" R=", 0
;
NB		.DB	0		; NUMBER OF BANKS
WEND		.DB	0		; END OF THE WINDOW (HIGH BYTE)
KBANK		.DB	0		; BANK OF OUR PAGE
WIDENT		.DB	0		; IDENTITY BANK OF THE WINDOW
CPYLEN		.DW	0		; BYTES COPIED BY REMAP2
ERRCNT		.DB	0
AERR		.DB	0		; ERRORS OF TEST A
FLIST		.FILL	16, 0		; TEST A: FIRST 8 ERRORS (BANK, READ)
FBANK		.DB	0		; FIRST ERROR: BANK
FADDR		.DW	0		; ... ADDRESS
FWANT		.DB	0		; ... EXPECTED
FREAD		.DB	0		; ... READ
CPAGE		.DB	0		; TEST B, D: PAGE
TBANK		.DB	0		; TEST B: BANK
SAVE		.FILL	256, 0		; TEST A: ORIGINAL BYTES
;
PRG_END		.EQU	$
;
#IF (PRG_END > (ORG_ADDR + $0E00))	; $xE00-$xEFF IS THE TEST GAP
	.ECHO	"*** ERROR: PROGRAM TOO BIG!!!\n"
	!!!
#ENDIF
;
	.END
