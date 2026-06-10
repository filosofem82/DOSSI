(*
  dosbox + turbo pascal 7.0 
  
  uses midas sound system 0.40A
  -----------------------------
  
  - google mdss040a.zip

  - unzip mdss040a.zip and copy realmode units to pascal\units
*)
program ISO_Demo;

uses
  midas,mplayer,s3m,crt,dos;

type
  TByteArray = array[0..64000] of byte;
  PByteArray = ^TByteArray;
  ByteArray = array[0..47] of Byte;

const
   { MIDAS }
   MAXCH=32;
   {}
   Pi = 3.1415926535898;
   {}
   vd:word=$a000;
   td:word=$b800;
   {}
  palette: ByteArray = (  { IBM vakiopaletti }
    0, 0, 0,    0, 0, 42,    0, 42, 0,    0, 42, 42,
    42, 0, 0,   42, 0, 42,   42, 21, 0,   42, 42, 42,
    21, 21, 21, 21, 21, 63,  21, 63, 21,  21, 63, 63,
    63, 21, 21, 63, 21, 63,  63, 63, 21,  63, 63, 63 );

var
  playing:boolean;
  key:array[0..127]of boolean;
  saveint09:pointer;
  info:pmpinformation;
  mp:pmoduleplayer;
  module:pmpmodule;
  PrevVol:array[0..MAXCH-1] of byte;
  str:array[0..256]of char;
  virscr1,virscr2,virscr3,virscr4,virscr5,virscr6,virscr7:pointer;
  fplace,fs1,vs1,vs2,vs3,vs4,vs5,vs6,vs7:word;
  {}
  txt_vs1,txt_vs2:word;
  txt_virscr1,txt_virscr2:pointer;
  {}
  a,b,d,e,f,g,h:integer;
  pal1,pal2:array[0..767]of byte;
  text_pal:array[0..15]of byte;
  {}
  sintable,costable:array[0..255]of integer;
  sin2table,cos2table:array[0..255]of integer;
  si1,si2:array[0..1500] of integer;
  s1,s2:byte;
  s3,s4,s5,s6,s7,s8:integer;
  angle:real;
  laapas:word;
  laskuri,laskuri2,x,y:integer;
  count,count2,count3:byte;
  {}
  dx,dy:real;
  val:byte;
  tmp:integer;
  merkkitavu:byte;
  c:byte;
  tdist,tangle:byte;
  sini_kekkonen,sini_kekkonen16:array[0..255] of byte;
  urho,urho2:integer;
  i, ColorIndex: Integer;
  pal_16:array[0..47] of byte;   { 16 v„ri„ x 3 RGB = 48 tavua }
  pal_256:array[0..767] of byte; { 256 v„ri„ x 3 RGB = 768 tavua }

{ -------- }

{ About sama kuin Astun Watcom C++:n MIDASvuMeter(i) -funktio }
function HaeVU(kanava : integer) : integer;
begin
  mp := midasmp;
  mp^.getinformation(@info);

  if (info <> nil) and (kanava < info^.numChannels) then
    HaeVU := info^.chans^[kanava].volumebar
  else
    HaeVU := 0;
end;

procedure Loadraw(filename:string; where:word);{ Raaakakuva lataaja.}
Var ff:file;
Begin
  Assign(ff,filename);
  Reset(ff,1);
  Blockread(ff,mem[where:0],64000);
  Close(ff);
End;


{ --------- gradient palette mcga to textmode 80x50 converter ------- }
{ -- use with Set80x50_asm; -- }
procedure Flip_MCGA_to_Text80x50_ASM(src_seg, dst_seg: word; dither_on: boolean); assembler;
asm
  push ds
  mov ax, [dst_seg]
  mov es, ax
  mov ax, [src_seg]
  mov ds, ax
  xor di, di
  xor dx, dx

@Y_Loop:
  xor cx, cx
@X_Loop:


  mov ax, dx
  shl ax, 8
  mov bx, ax
  shl ax, 2
  add ax, bx

  mov bx, cx
  shl bx, 2
  add bx, ax

  mov al, [bx]
  mov ah, al


  cmp [dither_on], 0
  je @NoDither

  and al, 15
  cmp al, 4
  jb @Light
  cmp al, 8
  jb @Medium
  cmp al, 12
  jb @Dark
  mov al, 219
  jmp @DoneDither
@Light:  mov al, 176; jmp @DoneDither
@Medium: mov al, 177; jmp @DoneDither
@Dark:   mov al, 178; jmp @DoneDither

@NoDither:
  mov al, 219

@DoneDither:

  shr ah, 4

  stosw

  inc cx
  cmp cx, 80
  jne @X_Loop

  inc dx
  cmp dx, 50
  jne @Y_Loop

  pop ds
end;

{ -- same as Flip_MCGA_to_Text80x50_ASM but pure pascal -- }
{ -- use with Set80x50_asm; -- }
procedure Flip_MCGA_to_Text80x50_Pascal(src_seg, dst_seg: word; use_div16, use_dither: boolean);
var
  x, y: integer;
  pixel: byte;
  color: byte;
  character: byte;
  src_ofs, dst_ofs: word;
begin
  for y := 0 to 49 do
  begin
    for x := 0 to 79 do
    begin
      { Poimitaan n„yte 320x200 puskurista (4x4 hypp„ys) }
{      src_ofs := (y * 4 * 320) + (x * 4);} { fuck this }
      src_ofs := (y * 1280) + (x shl 2);
      pixel := mem[src_seg:src_ofs];

      { Oletusarvot }
      color := pixel;
      character := 219; { Û }

      {  V„risovitus 256 -> 16 }
      if use_div16 then
        color := pixel shr 4
      else
        color := pixel and $0F; { maskaus }

      { Dithering merkeill„ (jos use_dither on p„„ll„) }
      if use_dither then
      begin
        case (pixel mod 16) of
          0..3:   character := 176; { ° Harva piste }
          4..7:   character := 177; { ± Puolikas }
          8..11:  character := 178; { ² Tihe„ }
          12..15: character := 219; { Û T„ysblokki }
        end;
      end;

      dst_ofs := (y * 80 + x) * 2;
      mem[dst_seg:dst_ofs] := character;
      mem[dst_seg:dst_ofs + 1] := color;
    end;
  end;
end;

procedure putpixel_txt(where:word; x,y :integer; col:byte);
var
  pos:word;
begin
      pos:=(y*80+x)*2;
      mem[where:pos] := 219;    { Û }
      mem[where:pos+1] := col;  { v„ri (attribuutti) }
end;

procedure circle_txt80x50(seg: word; x_keski, y_keski, r: integer; vari: byte);
var
  x, y, d: integer;

  procedure putpixel_vs(x, y: integer; c: byte);
  var
     pos:word;
  begin
    if (x >= 0) and (x < 79) and (y >= 0) and (y < 49) then
      begin
      pos:=(y*80+x)*2;
      mem[seg:pos] := 219;     { Û }
      mem[seg:pos+1] := vari;  { v„ri (attribuutti) }
  end;
 end;

begin
  x := 0;
  y := r;
  d := 3 - 2 * r;

  while x <= y do
  begin
    putpixel_vs(x_keski + x, y_keski + y, vari);
    putpixel_vs(x_keski - x, y_keski + y, vari);
    putpixel_vs(x_keski + x, y_keski - y, vari);
    putpixel_vs(x_keski - x, y_keski - y, vari);
    putpixel_vs(x_keski + y, y_keski + x, vari);
    putpixel_vs(x_keski - y, y_keski + x, vari);
    putpixel_vs(x_keski + y, y_keski - x, vari);
    putpixel_vs(x_keski - y, y_keski - x, vari);

    if d < 0 then
      d := d + 4 * x + 6
    else
    begin
      d := d + 4 * (x - y) + 10;
      dec(y);
    end;
    inc(x);
  end;
end;

 { ---- Textmode Line ---- }
procedure drawline_txt(x1, y1, x2, y2: integer; seg: word; color: byte);
var
  dx, dy, steps, i: integer;
  x, y, xinc, yinc: real;
  offset: word;
begin
  dx := x2 - x1;
  dy := y2 - y1;

  if abs(dx) > abs(dy) then
    steps := abs(dx)
  else
    steps := abs(dy);

  if steps = 0 then exit;

  xinc := dx / steps;
  yinc := dy / steps;

  x := x1;
  y := y1;

  for i := 0 to steps do
  begin
    { Tarkista rajat }
    if (round(x) >= 0) and (round(x) < 80) and (round(y) >= 0) and (round(y) < 50) then
    begin
      offset := (round(y) * 80 + round(x)) * 2;
      mem[seg:offset] := 219;      { Û  }
      mem[seg:offset+1] := color;  { v„ri (attribuutti) }
    end;
    x := x + xinc;
    y := y + yinc;
  end;
end;

{ --- same as procedure pal -- }
procedure set_text_palette_color(ColorNo, R, G, B: byte); assembler;
asm
  mov dx, 03C8h
  mov al, [ColorNo]
  out dx, al
  inc dx
  mov al, [R]
  out dx, al
  mov al, [G]
  out dx, al
  mov al, [B]
  out dx, al
end;

procedure setpal_txt;
var
  a, luutia: integer;
begin
  for a := 0 to 15 do
  begin
    luutia := text_pal[a];
    if luutia < 0 then luutia := 0;
    if luutia > 255 then luutia := 255;
    set_text_palette_color(a, pal1[luutia*3], pal1[luutia*3+1], pal1[luutia*3+2]);
  end;
end;

procedure set_txt80x25;
begin
  asm
   mov ax,3h
   int 10h
  end;
end;

PROCEDURE Set80x50_ASM; assembler;
asm

{    *** 80x50 Tilan Asetus (400 Scanlinea + 8x8 Fontti) *** }

  mov ax, $1202
  mov bl, $30
  int $10

  mov ax, $0003
  int $10

  mov ax, $1112
  mov bx, $0000
  int $10

  mov ah, $01
  mov cx, $2000
  int $10

  mov ax, $1003
  mov bl, $00
  int $10

  mov ax, $0200
  mov bx, $0000  { BH=0 (Display page 0) }
  mov dx, $0000  { DH=0 (Row 0), DL=0 (Col 0) }
  int $10
end;

procedure flip_txt80x25(src,dst:word); assembler;
asm
  push ds
  mov ax,dst
  mov es,ax
  mov ax,src
  mov ds,ax
  xor si,si
  xor di,di
  mov cx,4000
  rep movsw
  pop ds
end;

procedure flip_txt80x50(src,dst:word); assembler;
asm
  push ds
  mov ax,dst
  mov es,ax
  mov ax,src
  mov ds,ax
  xor si,si
  xor di,di
  mov cx,8000
  { mov cx,4000 } { 4000 cells = 4000 words --> Ei vaikutusta. }
  rep movsw
  pop ds
end;

procedure cls_txt80x25(msg:word); assembler;
asm
  mov es,msg
  xor di,di
  xor ax,ax
  mov cx,4000
  rep stosw
end;

procedure cls_txt80x50(msg:word); assembler;
asm
  mov es,msg
  xor di,di
  xor ax,ax
  mov cx,8000
  rep stosw
end;

{ --- MCGA 13h Mode proceduret --- }
procedure circle(seg: word; x_keski, y_keski, r: integer; vari: byte);
var
  x, y, d: integer;

  { Sisäinen peocedure käyttää nyt tuota 'seg' parametria }
  procedure putpixel_vs(x, y: integer; c: byte);
  begin
    if (x >= 0) and (x < 320) and (y >= 0) and (y < 200) then
      mem[seg:(y * 320) + x] := c;
  end;

begin
  x := 0;
  y := r;
  d := 3 - 2 * r;

  while x <= y do
  begin
    putpixel_vs(x_keski + x, y_keski + y, vari);
    putpixel_vs(x_keski - x, y_keski + y, vari);
    putpixel_vs(x_keski + x, y_keski - y, vari);
    putpixel_vs(x_keski - x, y_keski - y, vari);
    putpixel_vs(x_keski + y, y_keski + x, vari);
    putpixel_vs(x_keski - y, y_keski + x, vari);
    putpixel_vs(x_keski + y, y_keski - x, vari);
    putpixel_vs(x_keski - y, y_keski - x, vari);

    if d < 0 then
      d := d + 4 * x + 6
    else
    begin
      d := d + 4 * (x - y) + 10;
      dec(y);
    end;
    inc(x);
  end;
end;

procedure set_320x200c256;
begin
 asm
  mov ax,13h
  int 10h
 end;
end;

procedure pal(c,r,g,b:byte); assembler;
asm
  mov dx,3c8h
  mov al,[c]
  out dx,al
  inc dx
  mov al,[r]
  out dx,al
  mov al,[g]
  out dx,al
  mov al,[b]
  out dx,al
end;

procedure flip(src,dst:word); assembler;
asm
  push ds
  mov ax,dst
  mov es,ax
  mov ax,src
  mov ds,ax
  xor si,si
  xor di,di
  mov cx,32000
  rep movsw
  pop ds
end;

procedure cls(msg:word); assembler;
asm
  mov es,msg
  xor di,di
  xor ax,ax
  mov cx,32768
  rep stosw
end;

procedure getfont; assembler;
asm
  mov ax,1130h
  mov bh,1
  int 10h
  mov fs1,es
  mov fplace,bp
end;

procedure retrace; assembler;
asm
  mov dx,3dah
  @vert1:
  in al,dx
  test al,8
  jz @vert1
  @vert2:
  in al,dx
  test al,8
  jnz @vert2
end;

procedure overlay(src,dst:word); assembler;
asm
  push ds
  mov es,dst
  mov ds,src
  mov cx,64000
  xor di,di
  cld
  @loop:
  xor al,al
  repnz scasb
  dec di
  mov al,ds:[di]
  stosb
  or cx,cx
  jnz @loop
  pop ds
end;

procedure transship(src,dst:word); assembler;
asm
  xor di,di
  @kap:
  xor ax,ax
  xor bx,bx
  mov es,src
  mov al,es:[di]
  mov es,dst
  add bl,es:[di]
  add ax,bx
  shr ax,1
  mov es:[di],al
  inc di
  cmp di,64000
  jne @kap
end;

procedure smooth320(msg:word); assembler;
asm
  mov es,msg
  xor di,di
  xor ax,ax
  xor bx,bx
  @kjf:
  mov al,es:[di-1]
  mov bl,es:[di+1]
  add ax,bx
  mov bl,es:[di-320]
  add ax,bx
  mov bl,es:[di+320]
  add ax,bx
  shr ax,2
  mov es:[di],al
  inc di
  cmp di,64000
  jne @kjf
end;

procedure smooth256(msg:word); assembler;
asm
  mov es,msg
  xor di,di
  xor ax,ax
  xor bx,bx
  @kjf:
  mov al,es:[di-1]
  mov bl,es:[di+1]
  add ax,bx
  mov bl,es:[di-256]
  add ax,bx
  mov bl,es:[di+256]
  add ax,bx
  shr ax,2
  mov es:[di],al
  inc di
  cmp di,0
  jne @kjf
end;

procedure flipnoblack(src,dst:word); assembler;
asm
  xor di,di
  @asko:
  mov es,src
  mov al,es:[di]
  cmp al,0
  je @pois
  mov es,dst
  mov es:[di],al
  @pois:
  inc di
  cmp di,64000
  jne @asko
end;

procedure delupdown(msg,how:word); assembler;
asm
  xor di,di
  mov es,msg
  xor al,al
  @ujo:
  mov es:[di],al
  inc di
  cmp di,how
  jne @ujo
  mov di,64000
  sub di,how
  @ujo2:
  mov es:[di],al
  inc di
  cmp di,64000
  jne @ujo2
end;

procedure line(x1,y1,x2,y2,sg:word;col:byte);
var
  ddx,ddy,sx,sy:word;
begin
  asm
  mov es,sg
  mov ax,y1
  mov bx,320
  imul bx
  mov di,x1
  add di,ax
  mov ax,x2
  mov bx,1
  sub ax,x1
  jnc @@1
  neg ax
  mov bx,0ffffh
  @@1:
  mov ddx,ax
  mov sx,bx
  mov ax,y2
  clc
  mov bx,320
  sub ax,y1
  jnc @@2
  neg ax
  mov bx,-320
  @@2:
  mov ddy,ax
  mov sy,bx
  cmp ax,ddx
  ja @@yGrtr
  mov cx,ddx
  inc cx
  mov bx,ddx
  shr bx,1
  @@x1:
  mov al, col
  mov [es:di],al
  add di,sx
  clc
  sub bx,ddy
  jnc @@xg
  add di,sy
  add bx,ddx
  @@xg:
  loop @@x1
  jmp @@ret
  @@yGrtr:
  mov cx,ddy
  inc cx
  mov bx,ddy
  shr bx,1
  @@y1:
  mov al, col
  mov [es:di],al
  add di,sy
  clc
  sub bx,ddx
  jnc @@yg
  add di,sx
  add bx,ddy
  @@yg:
  loop @@y1
  @@ret:
  end;
end;

procedure flipnocolor(src,dst:word; color:byte); assembler;
asm
  xor di,di
  @asko:
  mov es,src
  mov al,es:[di]
  cmp al,color
  je @pois
  mov es,dst
  mov es:[di],al
  @pois:
  inc di
  cmp di,64000
  jne @asko
end;

function fileexists(filename:string):boolean;
var
  fle:file;
begin
  {$I-}
  assign(fle,filename);
  filemode:=0;
  reset(fle);
  close(fle);
  {$I+}
  fileexists:=(ioresult=0)and(filename<>'');
end;

function otakoko(filename:string):longint;
var
  testing:file of byte;
begin
  assign(testing,filename);
  reset(testing);
  otakoko:=filesize(testing);
  close(testing);
end;

procedure txt(wrx,wry:word;txt:string;sg:word);
var
  a1,a2,a3,a4:byte;
begin
  for a1:=1to length(txt)do for a2:=0to 7do for a3:=0to 7do
    if((mem[fs1:fplace+ord(txt[a1])*8+(a2)]shl(a3))and 128)<>0then begin
      mem[sg:(wry+(a2*2))*320+((a1-1)*14)+(a3*2)+wrx]:=255;
      mem[sg:(wry+(a2*2))*320+((a1-1)*14)+(a3*2)+wrx+1]:=255;
      mem[sg:(wry+(a2*2))*320+((a1-1)*14)+(a3*2)+wrx+320]:=255;
      mem[sg:(wry+(a2*2))*320+((a1-1)*14)+(a3*2)+wrx+321]:=255;
    end;
end;

function toasciiz(dest:pchar;str:string):pchar;
var
  spos,slen:integer;
begin
  spos:=0;
  slen:=ord(str[0]);
  while spos<slen do begin
    dest[spos]:=str[spos+1];
    spos:=spos+1;
  end;
  dest[spos]:=chr(0);
  toasciiz:=dest;
end;

procedure pmus(moda:string);
begin
  toasciiz(str,moda);
  module:=midasloadmodule(str,@mps3m,nil);
  playing:=true;
  midasplaymodule(module,0);
end;

procedure smus;
begin
  midasstopmodule(module);
  playing:=false;
  midasfreemodule(module);
end;

procedure duo(duppos,durpos:integer);
begin
  repeat
    mp:=midasmp;
    mp^.getinformation(@info);
  until((info^.pos)=duppos)and((info^.row)>=durpos);
end;

procedure ffb(dl0:integer);
begin
  for a:=0to 63do begin
    for b:=0to 767do if pal2[b]<pal1[b]then inc(pal2[b]);
    for b:=0to 255do pal(b,pal2[b*3],pal2[b*3+1],pal2[b*3+2]);
    delay(dl0);
  end;
end;

procedure ftb(dl0:integer);
begin
  for a:=0to 63do begin
    for b:=0to 767do if pal2[b]>0then dec(pal2[b]);
    for b:=0to 255do pal(b,pal2[b*3],pal2[b*3+1],pal2[b*3+2]);
    delay(dl0);
  end;
end;

procedure ffw(dl0:integer);
begin
  for a:=0to 63do begin
    for b:=0to 767do if pal2[b]>pal1[b]then dec(pal2[b]);
    for b:=0to 255do pal(b,pal2[b*3],pal2[b*3+1],pal2[b*3+2]);
    delay(dl0);
  end;
end;

procedure ftw(dl0:integer);
begin
  for a:=0to 63do begin
    for b:=0to 767do if pal2[b]<63then inc(pal2[b]);
    for b:=0to 255do pal(b,pal2[b*3],pal2[b*3+1],pal2[b*3+2]);
    delay(dl0);
  end;
end;

procedure pcx(fln:string;sg,kuva_x,kuva_y:word);
var
  pcxfile:text;
  cox,co,readoff,ptrot:word;
  data,pcount,pcloop:byte;
  rdt:char;
begin
  assign(pcxfile,fln);
  reset(pcxfile);
  for co:=0to 127do read(pcxfile,rdt);
  ptrot:=0;
  readoff:=0;
  for co:=0to(kuva_y-1)do begin
    cox:=0;
    while cox<kuva_x do begin
      read(pcxfile,rdt);
      data:=ord(rdt);
      if(data and $C0)=$C0then begin
        inc(ptrot);
        pcount:=data and $3F;
        read(pcxfile,rdt);
        data:=ord(rdt);
        for pcloop:=1to pcount do begin
          mem[sg:readoff]:=data;
          inc(readoff);
        end;
        cox:=cox+pcount;
      end else begin
        mem[sg:readoff]:=data;
        inc(readoff);
        inc(cox);
      end;
      inc(ptrot);
    end;
  end;
  read(pcxfile,rdt);
  for co:=0to 767do begin
    read(pcxfile,rdt);
    pal1[co]:=ord(rdt)shr 2;
  end;
  close(pcxfile);
end;

procedure setpal;
var
  jaa:byte;
begin
  for a:=0to 255do pal(a,pal1[a*3],pal1[a*3+1],pal1[a*3+2]);
end;

{ -- use with Set80x50_asm; -- }
procedure Flip_MCGA_to_ASCII(src_seg:word; dst_seg:word; valitse:boolean);
const
  { ASCII-ramppi tummasta vaaleaan, 16 astetta }
  ASCII_RAMP : array[0..15] of byte = (
    32,   { 'tyhj„' }
    46,   { '.' }
    44,   { ',' }
    45,   { '-' }
    126,  { '~' }
    58,   { ':' }
    59,   { ';' }
    61,   { '=' }
    33,   { '!' }
    63,   { '?' }
    111,  { 'o' }
    120,  { 'x' }
    37,   { '%' }
    64,   { '@' }
    77,   { 'M' }
    87    { 'W' }
  );

  KAANNETTY_ASCII_RAMP : array[0..15] of byte = (
  { ASCII-ramppi vaaleasta tummaan, 16 astetta }
    87,   { 'W' }
    77,   { 'M' }
    64,   { '@' }
    37,   { '%' }
    120,  { 'x' }
    111,  { 'o' }
    63,   { '?' }
    33,   { '!' }
    61,   { '=' }
    59,   { ';' }
    58,   { ':' }
    126,  { '~' }
    45,   { '-' }
    44,   { ',' }
    46,   { '.' }
    32   { 'tyhj„' }
);

var
  x, y   : integer;
  px, py : integer;
  sum    : word;
  avg    : byte;
  idx    : byte;
  src_ofs: word;
  dst_ofs: word;

begin
  for y := 0 to 49 do
  begin
    for x := 0 to 79 do
    begin
      { Lasketaan 4x4 lohkon kirkkausarvojen keskiarvo }
    sum := 0;

      for py := 0 to 3 do
        for px := 0 to 3 do
        begin
          src_ofs := ((y shl 2 + py) * 320) + (x shl 2 + px);
         { jaetaan l„hde 4000 merkki„ 16:lla = 250 }
          sum := sum + (mem[src_seg:src_ofs] shr 4);
        end;

      { Kirjoitetaan tekstimuistiin: merkki + attribuutti }
      {dst_ofs := (y * 80 + x) * 2;}
      dst_ofs := (y shl 7) + (y shl 5) + (x shl 1);

 if valitse then
      mem[dst_seg:dst_ofs] := ASCII_RAMP[sum] { TRUE }
  else
      mem[dst_seg:dst_ofs] := KAANNETTY_ASCII_RAMP[sum]; { FALSE }

      mem[dst_seg:dst_ofs+1] := $0F; { valkoinen mustalla }
    end;
  end;
end;

{ -- use with mode 13h --- }
procedure Flip_MCGA_ascii(src_seg, dst_seg: word; PC_Fontti: boolean);
const
  PC_FONT_DATA : array[0..7, 0..3] of Byte = (
    ($0,$0,$0,$0),
    ($2,$0,$2,$0),
    ($6,$0,$6,$0),
    ($6,$2,$6,$2),
    ($A,$0,$A,$0),
    ($A,$4,$A,$4),
    ($A,$A,$A,$A),
    ($F,$F,$F,$F)
  );

  AMIGA_FONT_DATA : array[0..7, 0..3] of Byte = (
    ($0,$0,$0,$0),
    ($1,$0,$1,$0),
    ($5,$0,$5,$0),
    ($5,$1,$5,$1),
    ($5,$5,$5,$5),
    ($D,$5,$D,$5),
    ($F,$7,$F,$7),
    ($F,$F,$F,$F)
  );

var
  x, y, rivi, bitti : integer;
  pixel, color_idx, ramp_idx : byte;
  dst_ofs : word;
begin
  for y := 0 to 49 do
    for x := 0 to 79 do
    begin
      pixel     := mem[src_seg : (y * 4) * 320 + (x * 4)];
      color_idx := pixel;
      ramp_idx  := pixel shr 5;  { 0..7 }

      for rivi := 0 to 3 do
        for bitti := 0 to 3 do
        begin
          dst_ofs := (y * 4 + rivi) * 320 + (x * 4 + bitti);

          if PC_Fontti then
          begin
            if (PC_FONT_DATA[ramp_idx][rivi] and ($8 shr bitti)) <> 0 then
              mem[dst_seg : dst_ofs] := color_idx
            else
              mem[dst_seg : dst_ofs] := 0;
          end
          else
          begin
            if (AMIGA_FONT_DATA[ramp_idx][rivi] and ($8 shr bitti)) <> 0 then
              mem[dst_seg : dst_ofs] := color_idx
            else
              mem[dst_seg : dst_ofs] := 0;
          end;
        end;
    end;
end;

procedure newint09; interrupt;
var
  keycode:byte;
begin
  asm
    in al,60h
    mov keycode,al
    in al,61h
    mov ah,al
    or al,80h
    out 61h,al
    mov al,ah
    out 61h,al
    mov al,20h
    out 20h,al
  end;
  if keycode<128then key[keycode]:=true else key[keycode and 127]:=false;
  if key[1]then begin
    if playing then smus;
    asm
      mov ax,3h
      int 10h
    end;
    midasclose;
    {}
    freemem(txt_virscr1,8000);
    freemem(txt_virscr2,8000);
    {}
    freemem(virscr1,65535);
    freemem(virscr2,65535);
  {  freemem(virscr3,65535);}
  {  freemem(virscr4,65535);}
  {  freemem(virscr5,65535);}
  {  freemem(virscr6,65535);}
  {  freemem(virscr7,65535);}
    setintvec($09,saveint09);
    writeln('esc voi voi..');
    halt;
  end;
end;

begin
{}
  getmem(txt_virscr1,8000);
  txt_vs1:=seg(txt_virscr1^);
  cls_txt80x50(txt_vs1);

  getmem(txt_virscr2,8000);
  txt_vs2:=seg(txt_virscr2^);
  cls_txt80x50(txt_vs2);
{}
  getmem(virscr1,65535);
  vs1:=seg(virscr1^);
  cls(vs1);

  getmem(virscr2,65535);
  vs2:=seg(virscr2^);
  cls(vs2);
{  getmem(virscr3,65535);
  vs3:=seg(virscr3^);
  cls(vs3);}
{  getmem(virscr4,65535);
  vs4:=seg(virscr4^);
  cls(vs4);}
{  getmem(virscr5,65535);
  vs5:=seg(virscr5^);
  cls(vs5);}
{  getmem(virscr6,65535);
  vs6:=seg(virscr6^);
  cls(vs6);}
{  getmem(virscr7,65535);
  vs7:=seg(virscr7^);
  cls(vs7);}
  midassetdefaults;
  midasinit;
 { ---------- }
 { midasclose;} { jostaki syystt„ „„nikortti
                pit„„ mekkalaa niin laitetaan tuo hiljent„m„„n „„ni„. }
 { ---------- }
  playing:=false;
  for a:=0to 127do key[a]:=false;
  getintvec($09,saveint09);
  setintvec($09,@newint09);
  getfont;

  for urho := 0 to 255 do
    sini_kekkonen[urho] := round(128 + 127 * sin(urho * Pi / 128));

  for urho2 := 0 to 255 do begin
    sini_kekkonen16[urho2] := round(7.5 + 7.5 * sin(urho2 * Pi / 128));
  end;

{
 asm
   mov ax,13h
   int 10h
 end;
}

 Set80x50_asm;

   cls_txt80x50(td);
   cls(vs1);

repeat

for y:=0 to 49 do for x:=0 to 79 do begin
 mem[vs1:(y*4)*320 + (x*4)]:=y*x shr 4*c;
end;

{
for y:=0 to 49 do for x:=0 to 79 do begin
 mem[vs1:(y*4) *320 + (x*4)]:=
     round(sqrt( ((x-39) * (x-39) ) + ( (y-24)*(y-24) ) ) ) + c;
end;
}

  inc(c);
  retrace;
Flip_MCGA_to_ASCII(vs1,td,false);          { false = inverted ascii ramp }
{Flip_MCGA_to_Text80x50_ASM(vs1,td,true);} { dithering = true tai false }

 until keypressed;

  asm
    mov ax,3h
    int 10h
  end;
  if playing then smus;
  midasclose;
    {}
    freemem(txt_virscr1,8000);
    freemem(txt_virscr2,8000);
    {}
  freemem(virscr1,65535);
  freemem(virscr2,65535);
{  freemem(virscr3,65535);}
{  freemem(virscr4,65535);}
{  freemem(virscr5,65535);}
{  freemem(virscr6,65535);}
{  freemem(virscr7,65535);}
  setintvec($09,saveint09);
  writeln('Saamelaisnuoret....joo.');
end.
