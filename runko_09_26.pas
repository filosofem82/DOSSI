program Retro_Demo_Engine_By_ISO;

{$mode objfpc}
{$H+}
{$R-}
{$Q-}

uses
  SDL2, Classes, SysUtils, openmpt,vga_font,crt;

const
  AUDIO_FREQ = 44100;
  AUDIO_SAMPLES = 2048;


type
{ --- 320x200 --- }
  TByteArray = array[0..65535] of Byte;
  PByteArray = ^TByteArray;

{ --- 640x400 --- }
  Big_ByteArray = array[0..255999] of Byte;
  _256k_ByteArray = ^Big_ByteArray;

{ --- SVGA 800x600 --- }
  TSVGA_Array = array[0..479999] of Byte;
  SVGA_Array = ^TSVGA_Array;

{ video player, 80x50 pixel mode effects }

  video_TByteArray = array[0..3999] of Byte;
  video_ByteArray = ^video_TByteArray;

  _video_TByteArray = array[0..7999] of Byte;
  _8000_video_ByteArray = ^_video_TByteArray;

{ -- lookup taulukot varuiksi jos haluat esilaskea. }
    taulu_256x256 = array[0..65535] of byte;
    LUT_256x256 = ^taulu_256x256;

    taulu_320x200 = array[0..63999] of byte;
    LUT_320x200 = ^taulu_320x200;


{ --- }

 {       Mode 12h (640x480c16) testing simulation.
    Yksi taso (plane) vie (640*480)/8 = 38 400 tavua.
       Kokeillaan tuttua 65536 tavun puskuria. }

  TPlanarVRAM = array[0..3] of array[0..65535] of Byte;
  PlanarArray = ^TPlanarVRAM;

 { Tyoskentelypuskuri 640x480 chunky-grafiikalle (1 tavu/pikseli, varit 0-15)
    lukee ja muuntaa datan bittitasoille. }

  T640x480Chunky = array[0..307199] of Byte;
  P640x480Chunky = ^T640x480Chunky;



   {     ModeX  (320x240c256) testing simulation.   }
  TModeX_Array = array[0..76799] of Byte; { 320 * 240 = 76 800 tavua }
  ModeX_Array = ^TModeX_Array;


{ --- }



type
  TVideoHeader = record
    framecount: LongInt;
    width: Word;
    height: Word;
  end;

{ --- }


var
  { 320x200 }
  vs1, vs2, vs3, vs4, vs5, vs6: PByteArray;

  { 640x400 --> 80x50 textmode }
  txt_vs1, txt_vs2, txt_vs3, txt_vs4 : _256k_ByteArray;

  { SVGA 800x600 }
  svga_vs1,svga_vs2:SVGA_Array;

  { videoille tai 80x50 pixel efekteille }
  video_vs1,video_vs2:video_ByteArray;
  dos_video_vs1,dos_video_vs2:_8000_video_ByteArray;

  { PLANAR-MODE TEST SHIT }
  { Virtuaaliset planaaripuskurit (Plane 0, 1, 2, 3) }
  planar_vs1, planar_vs2: PlanarArray;

  { Chunky-puskuri 640x480 planar mode efektille }
  planar_chunky_buffer: P640x480Chunky;

  modex_vs1,modex_vs2:ModeX_Array;

  { --- }

  { LOOKUP-Tables }

  { fucking useless nowdays, but if you need. }
  texture_256x256:LUT_256x256;
  texture_320x200:LUT_320x200;


  { --- SDL --- }
  window: PSDL_Window;
  renderer: PSDL_Renderer;
  texture: PSDL_Texture;
  running: Boolean;
  event: TSDL_Event;
  FontTexture: PSDL_Texture; // Fontti textuuri --> SDL


  { Musan }
  music_file: string;
  openmpt_mod: openmpt_module;
  current_order, current_row: Integer;

  { -- Oldschool demoscene style :D -- }
  palette: array[0..255] of Cardinal;
  palette16: array[0..15] of Cardinal;
  pal1,pal2: array[0..767] of Byte;
  f1:file;
  paletti: Byte;
  x,y,z: word;
  a,b,c,e:word;
  d,f:integer;
  {q,w,ww,dd:word; }
  q:word;
  w,ww,dd:integer;
  xx,yy,zz:word;
  tdist,tangle:byte;
  sintable, costable: array[0..255] of Integer;
  sin2table, cos2table: array[0..255] of Integer;
  si1: array[0..255] of Byte;
  sini_kekkonen16:array[0..255] of byte;
  urho2:word;
  liika,puku:word;
  tunneli1,tunneli2,tunneli3,tunneli4:word;
  kokoa_tunneli:longword;

 { --- Video Playerin muuttujat --- }
  videofile: file;
  header: TVideoHeader;
  key: array[0..127] of boolean;
  frame: LongInt;
  speed: word;



{ --- SDL2 Audio Callback --- }
procedure AudioCallback(userdata: Pointer; stream: PUInt8; len: LongInt); cdecl;
var
  samples_needed: NativeUInt;
  samples_rendered: NativeUInt;
  buffer_int: PSmallInt;
begin
  if openmpt_mod = nil then
  begin
    FillChar(stream^, len, 0);
    Exit;
  end;

  samples_needed := len div 4;  // 2 channels * 2 bytes per sample
  buffer_int := PSmallInt(stream);


  samples_rendered := openmpt_module_read_interleaved_stereo(
    openmpt_mod,
    AUDIO_FREQ,
    samples_needed,
    PSingle(buffer_int)
  );


  if samples_rendered < samples_needed then
    FillChar(buffer_int[samples_rendered * 2], (samples_needed - samples_rendered) * 4, 0);
end;

{ --- Musiikin alustus --- }
function InitMusic(filename: string): Boolean;
var
  filedata: TMemoryStream;
  error: Integer;
  audio_spec: TSDL_AudioSpec;
begin
  Result := False;

  if not FileExists(filename) then
  begin
    WriteLn('Ei l√∂ydy musa tiedostoa... ', filename);
    Exit;
  end;

  // Lataa moduuli
  filedata := TMemoryStream.Create;
  try
    filedata.LoadFromFile(filename);

    error := 0;
    openmpt_mod := openmpt_module_create_from_memory2(
      filedata.Memory,
      filedata.Size,
      nil, nil, nil, nil,
      @error,
      nil,
      nil
    );

    if openmpt_mod = nil then
    begin
      WriteLn('Oho... Moduulin lataus ep√§onnistui! ', error);
      Exit;
    end;

    // Aseta looppaamaan
    openmpt_module_set_repeat_count(openmpt_mod, -1);

  finally
    filedata.Free;
  end;

  // Alusta SDL audio
  FillChar(audio_spec, SizeOf(audio_spec), 0);
  audio_spec.freq := AUDIO_FREQ;
  audio_spec.format := AUDIO_S16SYS;
  audio_spec.channels := 2;
  audio_spec.samples := AUDIO_SAMPLES;
  audio_spec.callback := @AudioCallback;
  audio_spec.userdata := nil;

  if SDL_OpenAudio(@audio_spec, nil) < 0 then
  begin
    WriteLn('SDL Audio ei toimi: ', SDL_GetError());
    Exit;
  end;

  // Aloita toisto
  SDL_PauseAudio(0);

  WriteLn('Musa soi!');
  WriteLn('');
  Result := True;
end;

procedure CloseMusic;
begin
  SDL_CloseAudio;

  if openmpt_mod <> nil then
  begin
    openmpt_module_destroy(openmpt_mod);
    openmpt_mod := nil;
  end;
end;

{ MIDAS-tyylinen synkronointifunktio }
procedure duo(duppos, durpos: integer);
begin
  repeat
    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
    SDL_Delay(1);
  until ((current_order) = duppos) and ((current_row) >= durpos);
end;

function HaeVU(kanava: integer): integer;
var
  vu: Single;
begin
  if openmpt_mod = nil then
  begin
    HaeVU := 0;
    exit;
  end;
  vu := openmpt_module_get_current_channel_vu_mono(openmpt_mod, kanava);
  { Skaalataan 0.0-1.0 --> 0-63 }
  HaeVU := round(vu * 63);
end;


{ --- Paletti jutut --- }
procedure setpal16(index:byte; r,g,b:byte);
begin
 { Skaalataan tarvittaessa 0..255 RGB-muotoon ARGB-tekstuuria varten }
 palette16[index]:=$FF000000 or (r shl 16) or (g shl 8) or b;
end;

procedure pal(c, r, g, b: Byte);
begin
  palette[c] := (r shl 16) or (g shl 8) or b or $FF000000;
end;

procedure setpal;
var
  i: Integer;
begin
  for i := 0 to 255 do
    pal(i, pal1[i*3], pal1[i*3+1], pal1[i*3+2]);
end;

procedure setpal_2;
var
  i: integer;
begin
  for i := 0 to 255 do
    palette[i] := (pal1[i*3] shl 18) or     { R: 0-63 -> 0-255 }
                  (pal1[i*3+1] shl 10) or   { G }
                  (pal1[i*3+2] shl 2) or    { B }
                  $FF000000;                { Alpha = 255 }
end;

{ dossin vakiopaletti }
procedure Set_IBM_Text_Palette(use_16_color_paletti:boolean);
const
  { Standardit IBM VGA -tekstimodon 16 perusvaria RGB-arvoina }
  IBM_Colors: array[0..15] of record r, g, b: Byte; end = (
    (r:  0; g:  0; b:  0), { 0: Musta }
    (r:  0; g:  0; b:170), { 1: Sininen }
    (r:  0; g:170; b:  0), { 2: Vihre‰ }
    (r:  0; g:170; b:170), { 3: Syaani }
    (r:170; g:  0; b:  0), { 4: Punainen }
    (r:170; g:  0; b:170), { 5: Magenta }
    (r:170; g:85;  b:  0), { 6: Ruskea / Tumma keltainen }
    (r:170; g:170; b:170), { 7: Vaalea harmaa }
    (r:85;  g:85;  b: 85), { 8: Tumma harmaa }
    (r:85;  g:85;  b:255), { 9: Kirkas sininen }
    (r:85;  g:255; b: 85), { 10: Kirkas vihre‰ }
    (r:85;  g:255; b:255), { 11: Kirkas syaani }
    (r:255; g:85;  b: 85), { 12: Kirkas punainen }
    (r:255; g:85;  b:255), { 13: Kirkas magenta }
    (r:255; g:255; b: 85), { 14: Keltainen }
    (r:255; g:255; b:255)  { 15: Valkoinen }
  );
var
  i: Integer;
begin

  if not use_16_color_paletti then
   begin
  for i := 0 to 15 do
    begin
    { Tallennetaan ARGB-muodossa SDL2:lle }
    palette16[i] := $FF000000 or
                  (IBM_Colors[i].r shl 16) or
                  (IBM_Colors[i].g shl 8)  or
                  IBM_Colors[i].b;
   end;
  end

  else

  for i := 0 to 255 do
    begin
    { Tallennetaan ARGB-muodossa SDL2:lle }
    palette[i] := $FF000000 or
                  (IBM_Colors[i and 15].r shl 16) or
                  (IBM_Colors[i and 15].g shl 8)  or
                  IBM_Colors[i and 15].b;
   end;
  { Jos attribuutit k‰ytt‰v‰t myˆs taustav‰rej‰ (16-127 tai 0-255),
    voit halutessasi kopioida palettia tai laajentaa sit‰ tarpeen mukaan. }
end;

{ --- oujee turbo pascal rulez.. }
procedure smooth320(src,dst:PByteArray);
 var
   x,y:integer;
   d:word;
begin
  for y:=0 to 199 do
   for x:=0 to 319 do
 begin
   d:=0;
   { Yl√§puoli: Y-1 }
    if (y > 0) then d:=d + src^[(y-1)*320+x];
   { Alapuoli Y+1 }
    if (y < 199) then d:=d + src^[(y+1)*320+x];
   { Vasen X-1 }
    if (x > 0) then d:=d + src^[y*320+(x-1)];
   { Oikea X+1 }
    if (x < 319) then d:=d + src^[y*320+(x+1)];
 { Keskiarvo kaikista ja tallennus kohteeseen." shr 2 = div 4 " }
  dst^[y*320+x]:=d shr 2
 end;
end;

procedure smooth256(src,dst:PByteArray);
 var
   x,y:integer;
   d:word;
begin
  for y:=0 to 255 do
   for x:=0 to 255 do
 begin
   d:=0;
   { Yl√§puoli: Y-1 }
    if (y > 0) then d:=d + src^[(y-1)*256+x];
   { Alapuoli Y+1 }
    if (y < 255) then d:=d + src^[(y+1)*256+x];
   { Vasen X-1 }
    if (x > 0) then d:=d + src^[y*256+(x-1)];
   { Oikea X+1 }
    if (x < 255) then d:=d + src^[y*256+(x+1)];
 { Keskiarvo kaikista ja tallennus kohteeseen." shr 2 = div 4 " }
  dst^[y*256+x]:=d shr 2
 end;
end;

procedure delupdown(dst: PByteArray; how: word);
var
  x, y: integer;
begin
  { Nollaa yl√§rivit: 0 .. how-1 }
  for y := 0 to how-1 do
    for x := 0 to 319 do
      dst^[y*320+x] := 0;

  { Nollaa alarivit: 200-how .. 199 }
  for y := 200-how to 199 do
    for x := 0 to 319 do
      dst^[y*320+x] := 0;
end;

procedure flipnoBlack(src, dst: PByteArray);
var
  a: word;
begin
  for a := 0 to 63999 do
    if src^[a] <> 0 then
      dst^[a] := src^[a];
end;

procedure flipnoColor(src, dst: PByteArray; vari:byte);
var
  a: word;
begin
  for a := 0 to 63999 do
    if src^[a] <> vari then
      dst^[a] := src^[a];
end;

procedure overlay(src, dst: PByteArray);
var
  a: word;
begin
  for a := 0 to 63999 do
    if dst^[a] = 0 then
      dst^[a] := src^[a];
end;

procedure transship(src, dst: PByteArray);
var
  a: word;
begin
  for a := 0 to 63999 do
    dst^[a] := (src^[a] + dst^[a]) shr 1; { div 2 }
end;

procedure cls(msg: PByteArray);
begin
  FillChar(msg^, 64000, 0);
end;

{ --- PCX-lataus --- }
(*
procedure pcx(fln: string; sg: PByteArray; kuva_x, kuva_y: Integer);
var
  f: file of Byte;
  data, pcount: Byte;
  readoff, cox, co: Integer;
begin
  Assign(f, fln);
  Reset(f);
  Seek(f, 128);

  readoff := 0;
  for co := 0 to (kuva_y - 1) do
  begin
    cox := 0;
    while cox < kuva_x do
    begin
      Read(f, data);
      if (data and $C0) = $C0 then
      begin
        pcount := data and $3F;
        Read(f, data);
        FillChar(sg^[readoff], pcount, data);
        Inc(readoff, pcount);
        Inc(cox, pcount);
      end
      else
      begin
        sg^[readoff] := data;
        Inc(readoff);
        Inc(cox);
      end;
    end;
  end;

  Seek(f, FileSize(f) - 768);
  for co := 0 to 767 do
  begin
    Read(f, data);
    pal1[co] := data;
  end;
  Close(f);
end;
*)
{ testi universaali pcx lataaja }
procedure pcx(fln: string; sg: Pointer; kuva_x, kuva_y: Integer);
var
  f: file of Byte;
  data, pcount: Byte;
  readoff, cox, co: Integer;
  p_dest: PByte; { Suora tavuosoitin muistiin }
begin
  Assign(f, fln);
  Reset(f);
  Seek(f, 128);

  { Otetaan raaka aloitusosoite talteen }
  p_dest := PByte(sg);
  readoff := 0;

  for co := 0 to (kuva_y - 1) do
  begin
    cox := 0;
    while cox < kuva_x do
    begin
      Read(f, data);
      if (data and $C0) = $C0 then
      begin
        pcount := data and $3F;
        Read(f, data);

        { Siirret‰‰n osoitinta readoff-tavun verran eteenp‰in ja t‰ytet‰‰n }
        FillChar((p_dest + readoff)^, pcount, data);

        Inc(readoff, pcount);
        Inc(cox, pcount);
      end
      else
      begin
        { Kirjoitetaan yksitt‰inen tavu suoraan osoitteeseen }
        (p_dest + readoff)^ := data;
        Inc(readoff);
        Inc(cox);
      end;
    end;
  end;

  { Paletin luku suoraan tiedoston lopusta }
  Seek(f, FileSize(f) - 768);
  for co := 0 to 767 do
  begin
    Read(f, data);
    pal1[co] := data;
  end;
  Close(f);

  setpal; { P‰ivitet‰‰n paletti }

end;


{ --- kamala Yksinkertainen demo-paletti --- }
procedure Make_Luutia_Demo_Palette;
var
  i: Integer;
begin
  // Luodaan yksinkertainen gradientti-paletti
  for i := 0 to 63 do
  begin
    pal(i, 0, 0, i * 4);           // Sininen gradientti
  end;
  for i := 64 to 127 do
  begin
    pal(i, (i - 64) * 4, 0, 255);  // Sinisest√§ purppuraan
  end;
  for i := 128 to 191 do
  begin
    pal(i, 255, (i - 128) * 4, 255 - (i - 128) * 4); // Purppurasta punaiseen
  end;
  for i := 192 to 255 do
  begin
    pal(i, 255, (i - 192) * 4, 0); // Punaisesta keltaiseen
  end;
end;


{ -- feidaukset -- }

{ Fade to black }
procedure ftb(dl0: integer);
var
  pal2: array[0..767] of Byte;
begin
  Move(pal1, pal2, 768);
  for a := 0 to 63 do
  begin
    for b := 0 to 767 do
      if pal2[b] > 0 then Dec(pal2[b]);
    for b := 0 to 255 do
      pal(b, pal2[b*3], pal2[b*3+1], pal2[b*3+2]);
    SDL_Delay(dl0);
  end;
end;

{ Fade from black }
procedure ffb(dl0: integer);
var
  pal2: array[0..767] of Byte;
begin
  FillChar(pal2, 768, 0);
  for a := 0 to 63 do
  begin
    for b := 0 to 767 do
      if pal2[b] < pal1[b] then Inc(pal2[b]);
    for b := 0 to 255 do
      pal(b, pal2[b*3], pal2[b*3+1], pal2[b*3+2]);
    SDL_Delay(dl0);
  end;
end;

procedure RotoZoom(x, y, scale: Integer; rot: Byte; src, dst: PByteArray);
var
  ddx, ddy, d2x, d2y: Integer;
  curr_i, curr_j: LongInt; { 16.16 kiintopiste }
  line_i, line_j: LongInt;
  ix, iy, px, py: Integer;
  sintable, costable: array[0..255] of Integer;
  sin2table, cos2table: array[0..255] of Integer;
begin
  { Lasketaan askeleet x- ja y-suunnissa (skaalaus ja rotaatio) }
  ddx := (costable[rot] * scale) div 256;
  ddy := (sintable[rot] * scale) div 256;
  d2x := (cos2table[rot] * scale) div 256; { Huom: yleens√§ cos(rot+90) }
  d2y := (sin2table[rot] * scale) div 256;

  { Aloituspiste (vasen yl√§kulma) }
  line_i := LongInt(x shl 8) - (ddx * 160) - (d2x * 100);
  line_j := LongInt(y shl 8) - (ddy * 160) - (d2y * 100);

  for iy := 0 to 199 do
  begin
    curr_i := line_i;
    curr_j := line_j;
    for ix := 0 to 319 do
    begin
      { Poimitaan pikseli sourcesta (olettaen 256x256 tekstuuri) }
      px := (curr_i shr 8) and 255;
      py := (curr_j shr 8) and 255;

      dst^[iy * 320 + ix] := src^[py shl 8 + px];

      { Siirryt√§√§n seuraavaan pikseliin rivill√§ }
      inc(curr_i, ddx);
      inc(curr_j, ddy);
    end;
    { Siirryt√§√§n seuraavalle riville }
    inc(line_i, d2x);
    inc(line_j, d2y);
  end;
end;

procedure putpixeli(dst: PByteArray; x, y: integer; c: byte);
begin

    {if (x >= 0) and (x < 320) and (y >= 0) and (y < 200) then}
      dst^[(y * 320) + x] := c;
end;


procedure circle(seg: PByteArray; x_keski, y_keski, r: integer; vari: byte);
var
  x, y, d: integer;

  { Sis√§inen peocedure k√§ytt√§√§ nyt tuota 'seg' parametria }
  procedure putpixel_vs(x, y: integer; c: byte);
  begin
    if (x >= 0) and (x < 320) and (y >= 0) and (y < 200) then
      seg^[(y * 320) + x] := c;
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

procedure Line(x1,y1,x2,y2:word; sg: PByteArray; col:byte);
var
  dx,dy:integer;
  sx,sy:integer;
  err,e2:integer;
  {offset:longint;}
begin
  dx := abs(x2-x1);
  dy := abs(y2-y1);

  if x1 < x2 then sx := 1 else sx := -1;
  if y1 < y2 then sy := 1 else sy := -1;

  err := dx - dy;

  while true do
  begin
    sg^[y1*320 + x1] := col;

    if (x1=x2) and (y1=y2) then exit;

    e2 := err shl 1;

    if e2 > -dy then
    begin
      err := err - dy;
      x1 := x1 + sx;
    end;

    if e2 < dx then
    begin
      err := err + dx;
      y1 := y1 + sy;
    end;
  end;
end;

{ --- }

procedure retrace;
{ Jos kaytat tata jostakin syysta niin aktivoi set_320x200 ja set_640x400 procedureissa: }
  {renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);}
begin
  SDL_Delay(16);
end;


{ --- SDL Flipit --- }

{ -- 320x200c256 mode 13h flippi -- }
procedure flip_320x200_to_sdl(src: PByteArray; use_palette:boolean);
const
  SCREEN_SIZE = 64000;

var
  pixels: Pointer;
  pitch, i: Integer;
  p32: PCardinal;
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;

      if use_palette then
    begin
      for i := 0 to SCREEN_SIZE - 1 do
        p32[i] := palette[src^[i]];
    end
    else
    begin
      for i := 0 to SCREEN_SIZE - 1 do
        p32[i] := (src^[i] shl 16) or (src^[i] shl 8) or src^[i] or $FF000000;
    end;
     SDL_UnlockTexture(texture);
   end;

  SDL_RenderClear(renderer); { varuiksi tyhjennys }
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;
{ ------------------ }

procedure flip_80x50_to_sdl(src: video_ByteArray; use_16_varinen_paletti:boolean);
var
  pixels: Pointer;
  pitch, i: Integer;
  p32: PCardinal;
  colIndex:byte;
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;
    for i := 0 to 3999 do
     begin
{      colIndex:=src^[i*2+1];}
      colIndex:=src^[i];


     if use_16_varinen_paletti then
       p32[i] := palette16[colIndex]
     else
       p32[i] := palette[colIndex];
     end;

    SDL_UnlockTexture(texture);
  end;
  SDL_RenderClear(renderer);
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;

{ --- SVGA Flippi --- }
procedure flip_800x600_to_sdl(src: SVGA_Array; use_palette: Boolean);
const
  SCREEN_SIZE = 480000; { 800 * 600 }
var
  pixels: Pointer;
  pitch, i: Integer;
  p32: PCardinal;
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;

    { Jaetaan logiikka kahteen t‰ysin puhtaaseen silmukkaan suorituskyvyn takia }
    if use_palette then
    begin

      for i := 0 to SCREEN_SIZE - 1 do
        p32[i] := palette[src^[i]];
    end
    else
    begin
      { Grayscale/suorabittimuunnos ilman palettia }
      for i := 0 to SCREEN_SIZE - 1 do
        p32[i] := (src^[i] shl 16) or (src^[i] shl 8) or src^[i] or $FF000000;
      end;

    SDL_UnlockTexture(texture);
  end;

  SDL_RenderClear(renderer);
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;



{ --- }

{ --- Pixel√∂inti / Down sampling --- }
procedure pixel_flip_to_sdl(src: PByteArray; block_size: integer);
var
  x, y, bx, by: integer;
  pixel: byte;
  p32: PCardinal;
  pixels: Pointer;
  pitch: integer;
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;
    { K√§yd√§√§n l√§pi ruutu block_size v√§lein }
    for y := 0 to (199 div block_size) do
      for x := 0 to (319 div block_size) do
      begin
        { Poimitaan yksi n√§yte pikseli blokin alusta }
        pixel := src^[(y * block_size * 320) + (x * block_size)];

        { T√§ytet√§√§n block_size x block_size alue samalla v√§rill√§ }
        for by := 0 to block_size - 1 do
          for bx := 0 to block_size - 1 do
            p32[((y * block_size + by) * 320) + (x * block_size + bx)] := palette[pixel];
      end;
    SDL_UnlockTexture(texture);
  end;
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;


{ --- Ruudun initialisoinnit --- }

{ ---  80x50c256 initialisointi --- }
procedure Set_80x50c256;
const
  SCREEN_W_80 = 80;
  SCREEN_H_50 = 50;

begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);

   {   SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '1'); --> Alla on ohjeet. }
   { '0' tai 'nearest' = Ter√§v√§t "palikkapikselit" (kuten DOSBox default) }
   { '1' tai 'linear'  = Pehme√§ skaalaus (muistuttaa enemm√§n CRT-monitoria) }
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');

  SDL_ShowCursor(SDL_DISABLE); { Piilottaa hiiren ruudulta. }

  window := SDL_CreateWindow('ISO Retro Demo',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    SCREEN_W_80, SCREEN_H_50,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

  {renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);}
  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC); { Korvaa  retrace:n }
  SDL_RenderSetLogicalSize(renderer, SCREEN_W_80, SCREEN_H_50);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING,
    SCREEN_W_80, SCREEN_H_50);
end;

{ -- 320x200c256 initialisointi -- }
procedure Set_320x200c256;
const
  SCREEN_W_320 = 320;
  SCREEN_H_200 = 200;

begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);

   {   SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '1'); --> Alla on ohjeet. }
   { '0' tai 'nearest' = Ter√§v√§t "palikkapikselit" (kuten DOSBox default) }
   { '1' tai 'linear'  = Pehme√§ skaalaus (muistuttaa enemm√§n CRT-monitoria) }
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');

  SDL_ShowCursor(SDL_DISABLE); { Piilottaa hiiren ruudulta. }

  window := SDL_CreateWindow('ISO Retro Demo',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    SCREEN_W_320, SCREEN_H_200,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

  {renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);}
  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC); { Korvaa retrace:n }
  SDL_RenderSetLogicalSize(renderer, SCREEN_W_320, SCREEN_H_200);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING,
    SCREEN_W_320, SCREEN_H_200);

end;

{ --- 640x400c256 initialisointi --- }
procedure Set_640x400c256;
const
  SCREEN_W_640 = 640;
  SCREEN_H_400 = 400;

begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);

   {   SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '1'); --> Alla on ohjeet. }
   { '0' tai 'nearest' = Ter√§v√§t "palikkapikselit" (kuten DOSBox default) }
   { '1' tai 'linear'  = Pehme√§ skaalaus (muistuttaa enemm√§n CRT-monitoria) }
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');

  SDL_ShowCursor(SDL_DISABLE); { Piilottaa hiiren ruudulta. }

  window := SDL_CreateWindow('ISO Retro Demo',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    SCREEN_W_640, SCREEN_H_400,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

 { renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);}
  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC); { Korvaa retrace:n }
  SDL_RenderSetLogicalSize(renderer, SCREEN_W_640, SCREEN_H_400);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING,
    SCREEN_W_640, SCREEN_H_400);
end;

{ --- 800x600c256 "SVGA" initialisointi --- }
procedure Set_SVGA_800x600c256;
const
  SCREEN_W_800 = 800;
  SCREEN_H_600 = 600;
begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);

  { '0' tai 'nearest' pit‰‰ retroilmeen ter‰v‰n‰ ilman sumennusta }
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');
  SDL_ShowCursor(SDL_DISABLE);

  window := SDL_CreateWindow('ISO Retro Demo - SVGA Mode',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    SCREEN_W_800, SCREEN_H_600,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC);
  SDL_RenderSetLogicalSize(renderer, SCREEN_W_800, SCREEN_H_600);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING,
    SCREEN_W_800, SCREEN_H_600);
end;

{ --- Textmode 80x50 jutut --- }
procedure Flip_MCGA_to_ASCII(src_seg: PByteArray; dst_seg:_256k_ByteArray; valitse:boolean);
const
  { ASCII-ramppi tummasta vaaleaan, 16 astetta }
  ASCII_RAMP : array[0..15] of byte = (
    32,   { 'tyhj√§' }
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
    32   { 'tyhj√§' }
);
(*
  LESBO_RAMPPI : array[0..3] of byte = (
  { Testing.... }
    176,177,178,219
);
*)
var
  x, y,i,j   : integer;
  px, py : integer;
  sum    : word;
  avg    : byte;
  idx    : byte;
  src_ofs: word;
  dst_ofs: word;
  valinta:byte;
  pixel, character: byte;
  font_line: byte;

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

          src_ofs := ((y shl 2 + py) * 320) + (x shl 2 + px); { optimoitu }

          sum := sum + (src_seg^[src_ofs] shr 4);
        end;

       idx:=sum shr 4;

      { Kirjoitetaan tekstimuistiin: merkki + attribuutti }
      {dst_ofs := (y * 80 + x) * 2;}
      { dst_ofs := (y shl 6 + y shl 4 + x) shl 1; }

      {dst_ofs := (y shl 7) + (y shl 5) + (x shl 1);}

 if valitse then

      valinta := ASCII_RAMP[idx] { TRUE } { Huom! Puolipiste puuttuu! }
  else

      valinta := KAANNETTY_ASCII_RAMP[idx]; { FALSE }

{ ----- }

      { Piirret√§√§n 8x8 merkki 640x400 puskuriin }

      for i := 0 to 7 do
      begin
        font_line := VGA_FONT_8x8[valinta, i];
        for j := 0 to 7 do
        begin
          if (font_line and ($80 shr j)) <> 0 then
            dst_seg^[(y * 8 + i) * 640 + (x * 8 + j)] := src_seg^[src_ofs]
          else
            dst_seg^[(y * 8 + i) * 640 + (x * 8 + j)] := 0; { Musta tausta }
        end;
      end;
    end;
  end;
end;

procedure txt_cls(msg: _256k_ByteArray);
begin
  FillChar(msg^, 256000, 0);
end;


{ 80x50 ---> 640x400 }
procedure txt_flip_80x50_640x400(src: video_ByteArray; dst: _256k_ByteArray; use_dither: boolean);
var
  x, y, i, j: integer;
  pixel, character: byte;
  font_line: byte;
  target_ofs: integer;
begin
  for y := 0 to 49 do
  begin
    for x := 0 to 79 do
    begin
      { Poimitaan n√§yte 80x50 puskurista }
      pixel := src^[y * 80 + x];

      character := 219; { Oletus: t√§ysblokki }

      { Vanha kunnon dithering-logiikkasi }
      if use_dither then
      begin
        case (pixel mod 16) of
          0..3:   character := 176;
          4..7:   character := 177;
          8..11:  character := 178;
          12..15: character := 219;
        end;
      end;

      { Piirret√§√§n 8x8 merkki 640x400 puskuriin }
      for i := 0 to 7 do
      begin
        font_line := VGA_FONT_8x8[character, i];
        for j := 0 to 7 do
        begin
          if (font_line and ($80 shr j)) <> 0 then
            dst^[(y * 8 + i) * 640 + (x * 8 + j)] := pixel
          else
            dst^[(y * 8 + i) * 640 + (x * 8 + j)] := 0; { Musta tausta }
        end;
      end;
    end;
  end;
end;

{ 320x200 ---> 640x400 }
procedure txt_flip_80x50(src: PByteArray; dst: _256k_ByteArray; use_dither: boolean);
var
  x, y, i, j: integer;
  pixel, character: byte;
  font_line: byte;
  target_ofs: integer;
begin
  for y := 0 to 49 do
  begin
    for x := 0 to 79 do
    begin
      { Poimitaan n√§yte 320x200 puskurista }
      pixel := src^[(y * 4 * 320) + (x * 4)];

      character := 219; { Oletus: t√§ysblokki }

      { Vanha kunnon dithering-logiikkasi }
      if use_dither then
      begin
        case (pixel mod 16) of
          0..3:   character := 176;
          4..7:   character := 177;
          8..11:  character := 178;
          12..15: character := 219;
        end;
      end;

      { Piirret√§√§n 8x8 merkki 640x400 puskuriin }
      for i := 0 to 7 do
      begin
        font_line := VGA_FONT_8x8[character, i];
        for j := 0 to 7 do
        begin
          if (font_line and ($80 shr j)) <> 0 then
            dst^[(y * 8 + i) * 640 + (x * 8 + j)] := pixel
          else
            dst^[(y * 8 + i) * 640 + (x * 8 + j)] := 0; { Musta tausta }
        end;
      end;
    end;
  end;
end;

{ ---  this + txt_flip_80x50 kanssa yhtaaikaa tms. en tieda.. --- }
procedure flip_txt_to_sdl(src: _256k_ByteArray);
var
  pixels: Pointer;
  pitch, i: Integer;
  p32: PCardinal;
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;
    { Huom! K√§yd√§√§n l√§pi 640 * 400 = 256 000 pikseli√§ }
    for i := 0 to 255999 do
      p32[i] := palette[src^[i]];
    SDL_UnlockTexture(texture);
  end;
  SDL_RenderClear(renderer);
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;


{ ================================================================ }

  { -- PLANAR Mode_12h & ModeX Testing shit Stuff start here -- }

{ ================================================================ }

procedure planar_cls(msg:PlanarArray);
begin
 fillchar(msg^,sizeof(TPlanarVRAM),0);
end;

// Asetetaan SDL2-ikkuna ja texture 640x480 Mode 12h -resoluutioon
procedure Set_Mode12h_640x480c16;
begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');
  SDL_ShowCursor(SDL_DISABLE);

  window := SDL_CreateWindow('ISO Retro Demo - Mode 12h',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    640, 480,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC);
  SDL_RenderSetLogicalSize(renderer, 640, 480);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING, 640, 480);
end;


{ 1. CHUNKY TO PLANAR (C2P)
 Ottaa 640x480 chunky-puskurin ja hajauttaa sen 4:lle eri bittitasolle }
procedure Convert_Chunky_To_Planar12h(src: P640x480Chunky; dst:PlanarArray);
var
  px, py, bit, plane: Integer;
  byte_offset: Word;
  bit_mask, pixel_value: Byte;
begin
  // Tyhjennet√§√§n kohde ennen bittien asetusta

    FillChar(dst^, SizeOf(TPlanarVRAM), 0); // testiksi pois

  for py := 0 to 479 do
  begin
    for px := 0 to 639 do
    begin
      // Luetaan pikseli (0-15) ja varmistetaan, ettei menn√§ 16 v√§rin yli (and $0F)
      pixel_value := src^[py * 640 + px] and $0F;

      // VGA-raudalla 1 tavu = 8 pikseli√§ horisontaalisesti. Lasketaan tavun paikka:
      byte_offset := (py * 80) + (px shr 3 {div 8});

      // Lasketaan bitti tavun sis√§ll√§ (VGA:ssa MSB eli ylin bitti on vasemmanpuolimmaisin pikseli)
      bit := 7 - (px mod 8);
      bit_mask := 1 shl bit;

      // Hajautetaan pikselin arvon bitrit 0, 1, 2 ja 3 vastaaville tasoille (Planes)
      for plane := 0 to 3 do
      begin
        if (pixel_value and (1 shl plane)) <> 0 then
          dst^[plane][byte_offset] := dst^[plane][byte_offset] or bit_mask;
      end;
    end;
  end;
end;

{ 2. PLANAR TO SCREEN (VGA DAC -> CRT)
 Lukee 4 bittitasoa, yhdist√§√§ ne 4-bittiseksi v√§riksi lennossa ja piirt√§√§ SDL2-texturelle }
procedure Render_Planar12h_To_SDL(src: PlanarArray {PPlanarVRAM});
var
  pixels: Pointer;
  pitch: Integer;
  p32: PCardinal;
  px, py, bit, plane: Integer;
  byte_offset: Word;
  bit_mask, color_index: Byte;

  gray:byte; {testing }
begin
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;

    for py := 0 to 479 do
    begin
      for px := 0 to 639 do
      begin
        // Paikallistetaan aito bittiosoite puskurista
        byte_offset := (py * 80) + (px shr 3 {div 8});
        bit := 7 - (px mod 8);
        bit_mask := 1 shl bit;

        // Ker√§t√§√§n lennossa bitti kerrallaan kaikilta 4 tasolta v√§ri-indeksi (0-15)
        color_index := 0;

        for plane := 0 to 3 do
        begin
          if (src^[plane][byte_offset] and bit_mask) <> 0 then
            color_index := color_index or (1 shl plane);
        end;
       { testing }
{        gray:=color_index*17;}

        (*
        p32[py * 640 + px] := $FF000000 or (gray shl 16) or (gray shl 8) or gray;{palette[color_index];}
        *)
        p32[py * 640 + px] := palette16[color_index];
      end;
    end;
    SDL_UnlockTexture(texture);
  end;

  SDL_RenderClear(renderer);
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;

{ -- MODEX shit testing stuff starts here -- }

procedure Set_ModeX_320x240c256;
const
  SCREEN_W_320 = 320;
  SCREEN_H_240 = 240;
begin
  if SDL_Init(SDL_INIT_VIDEO or SDL_INIT_AUDIO) <> 0 then Halt(1);
  SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, '0');
  SDL_ShowCursor(SDL_DISABLE);

  window := SDL_CreateWindow('ISO Retro Demo - Mode X',
    SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
    SCREEN_W_320, SCREEN_H_240,
    SDL_WINDOW_SHOWN or SDL_WINDOW_FULLSCREEN_DESKTOP);

  renderer := SDL_CreateRenderer(window, -1, SDL_RENDERER_ACCELERATED or SDL_RENDERER_PRESENTVSYNC);
  SDL_RenderSetLogicalSize(renderer, SCREEN_W_320, SCREEN_H_240);

  texture := SDL_CreateTexture(renderer,
    SDL_PIXELFORMAT_ARGB8888,
    SDL_TEXTUREACCESS_STREAMING,
    SCREEN_W_320, SCREEN_H_240);
end;

procedure flip_modex_to_sdl(src: ModeX_Array; use_palette: Boolean);
const
  SCREEN_W = 320;
  SCREEN_H = 240;
var
  pixels: Pointer;
  pitch, px, py: Integer;
  p32: PCardinal;
  chunky_index: Integer;
  color_index: Byte;
  { 4 tasoa (planes), jokaisessa tasossa 80 tavua per rivi (80 * 240 = 19200 tavua) }
  virtual_vram: array[0..3] of array[0..19199] of Byte;
  plane, plane_offset: Integer;
begin
  { 1. VAIHE: Chunky -> Planar muunnos (Simuloidaan aito Mode X sarakemuoto) }
  for py := 0 to SCREEN_H - 1 do
  begin
    for px := 0 to SCREEN_W - 1 do
    begin
      chunky_index := py * SCREEN_W + px;
      color_index := src^[chunky_index];

      { Sarakkeen kaksi alinta bitti‰ m‰‰r‰‰ tason (0-3) }
      plane := px and 3;

      { Paikka tason sis‰ll‰: (rivi * 80 tavua) + (sarake jaettuna 4:ll‰) }
      plane_offset := (py * 80) + (px shr 2);

      virtual_vram[plane][plane_offset] := color_index;
    end;
  end;

  { 2. VAIHE: Planar VRAM -> N‰ytˆnohjaimen ARGB-puskuri }
  if SDL_LockTexture(texture, nil, @pixels, @pitch) = 0 then
  begin
    p32 := pixels;

    for py := 0 to SCREEN_H - 1 do
    begin
      for px := 0 to SCREEN_W - 1 do
      begin
        plane := px and 3;
        plane_offset := (py * 80) + (px shr 2);

        { Luetaan aito v‰riarvo suoraan emuloidusta bittitasosta }
        color_index := virtual_vram[plane][plane_offset];

        if use_palette then
          p32[py * SCREEN_W + px] := palette[color_index]
        else
          p32[py * SCREEN_W + px] := (color_index shl 16) or
                                     (color_index shl 8) or
                                     color_index or $FF000000;
      end;
    end;
    SDL_UnlockTexture(texture);
  end;

  SDL_RenderClear(renderer);
  SDL_RenderCopy(renderer, texture, nil, nil);
  SDL_RenderPresent(renderer);
end;

{ ================================================================ }


{ -------- Video functions -------- }
procedure LoadFrame_dos(framenum: LongInt; minne:_8000_video_ByteArray);
const
  FRAME_SIZE_DOS = 8000; { 80*50*2 dos rulez.}
var
  offset: LongInt;
begin
  { Calculate offset: header(8) + framenum * FRAME_SIZE }
  offset := 8 + (framenum * FRAME_SIZE_DOS);

  Seek(videofile, offset);
  BlockRead(videofile,  {dos_video_vs1^}minne^, FRAME_SIZE_DOS);
 {setpal;}
end;

procedure LoadFrame(framenum: LongInt; minne:video_ByteArray);
const
  FRAME_SIZE = 4768; { 4k + paletti }
var
  offset: LongInt;
begin
  { Calculate offset: header(8) + framenum * FRAME_SIZE }
  offset := 8 + (framenum * FRAME_SIZE);

  Seek(videofile, offset);
  { Luetaan 4000 tavua pikseleina }
  BlockRead(videofile,  {video_vs1^}minne^, 4000{FRAME_SIZE});


  { Luetaan paletti }
  BlockRead(videofile,  pal1, 768);
  { Paivita paletti }
  setpal;
end;

{ ---- }

{ toimii calcpal combinen avulla tehtyjen videoiden kanssa ainakin. Ehka dossin true textmode efekteissa. ehka. }
procedure konvertoi_80x50_to_640x400_merkeilla(src: _8000_video_ByteArray; dst: _256k_ByteArray;
                                               use_dither: boolean; vari_lahde: boolean);
var
  x, y, i, j: integer;
  character, color_index: byte;
  pixel, font_line: byte;
  video_ofs, dst_line_ofs: integer;
begin
  for y := 0 to 49 do
  begin
    for x := 0 to 79 do
    begin
      video_ofs := (y * 80 + x) * 2;

      { Luetaan aito DOS-datavaihtoehto: [Merkki, Attribuutti] }
      character   := src^[video_ofs];
      color_index := src^[video_ofs + 1] and $0F; { 0-15 varit }

      { Paatetaan ditheroinnin/muunnoksen ohjausarvo (0-15) }
      if vari_lahde then
        pixel := color_index
      else
        { Jos haetaan merkista, skaalataan tai pidetaan 0-15 alueella }
        pixel := character mod 16;

      { TƒYSI 4-IN-1 LOGIIKKA }
      if use_dither then
      begin
        { Vaihtoehdot 3 ja 4: Korvataan merkki dither-rampilla }
        case pixel of
          0..3:   character := 176;
          4..7:   character := 177;
          8..11:  character := 178;
          12..15: character := 219;
        end;
      end
      else if vari_lahde then
      begin
        { Vaihtoehto 2: Ei ditherˆid‰, mutta v‰ri m‰‰r‰‰ merkin valinnan! }
        { Esimerkiksi: k‰ytet‰‰n v‰ri‰ valitsemaan jokin hauska fonttimerkki }
        character := character; { Voit antaa olla alkuper‰inen tai keksi‰ t‰h‰n oman kikan }
      end;
      { Vaihtoehto 1 (false, false): Ei tehd‰ mit‰‰n, k‰ytet‰‰n aitoa merkki‰ suoraan! }

      { Merkin piirto 640x400 puskuriin }
      for i := 0 to 7 do
      begin
        font_line := VGA_FONT_8x8[character, i];
        dst_line_ofs := ((y * 8) + i) * 640 + (x * 8);

        for j := 0 to 7 do
        begin
          if (font_line and ($80 shr j)) <> 0 then
            dst^[dst_line_ofs + j] := color_index
          else
            dst^[dst_line_ofs + j] := 0; { Musta tausta }
        end;
      end;

    end;
  end;
end;

{ --- video testing loppuu --- }


{ -- main -- }
begin

{ --- Oujee! Biltema MotorWorks = BMW --- }

   { -- 320x200 -- }
  GetMem(vs1, 65536);
  FillChar(vs1^, 65536, 0);
  GetMem(vs2, 65536);
  FillChar(vs2^, 65536, 0);
  GetMem(vs3, 65536);
  FillChar(vs3^, 65536, 0);
  GetMem(vs4, 65536);
  FillChar(vs4^, 65536, 0);
  GetMem(vs5, 65536);
  FillChar(vs5^, 65536, 0);
  GetMem(vs6, 65536);
  FillChar(vs6^, 65536, 0);

  { -- 640x400 --> textmode "80x50" or just 640x400 effects -- }
  GetMem(txt_vs1, 256000);
  FillChar(txt_vs1^, 256000, 0);
  GetMem(txt_vs2, 256000);
  FillChar(txt_vs2^, 256000, 0);
  GetMem(txt_vs3, 256000);
  FillChar(txt_vs3^, 256000, 0);
  GetMem(txt_vs4, 256000);
  FillChar(txt_vs4^, 256000, 0);

  { -- SVGA 800x600 -- }
  GetMem(svga_vs1, 480000);
  FillChar(svga_vs1^, 480000, 0);
  GetMem(svga_vs2, 480000);
  FillChar(svga_vs2^, 480000, 0);

 { video bufferit }
  GetMem(video_vs1, 4000);
  FillChar(video_vs1^, 4000, 0);
  GetMem(video_vs2, 4000);
  FillChar(video_vs2^, 4000, 0);

  GetMem(dos_video_vs1, 8000);
  FillChar(dos_video_vs1^, 8000, 0);
  GetMem(dos_video_vs2, 8000);
  FillChar(dos_video_vs2^,8000, 0);


  { for pre-calculated lookup-tables }
  GetMem(texture_320x200, 64000);
  FillChar(texture_320x200^, 64000, 0);



  { -- Mode12h & Chunky -- }
  GetMem(planar_vs1, SizeOf(TPlanarVRAM));
  planar_cls(planar_vs1);
  GetMem(planar_vs2, SizeOf(TPlanarVRAM));
  planar_cls(planar_vs2);

  GetMem(planar_chunky_buffer,SizeOf(T640x480Chunky));
  FillChar(planar_chunky_buffer^, 307200, 0);

  { ModeX }
  GetMem(modex_vs1, 76800);
  FillChar(modex_vs1^, 76800, 0);
  GetMem(modex_vs2, 76800);
  FillChar(modex_vs2^, 76800, 0);
  { -- end -- }


{  Set_80x50c256; }          { 80x50 mode }
{  Set_320x200c256; }        { 13h mode }
{  Set_SVGA_800x600c256; }   { SVGA 800x600 }
{  Set_640x400c256; }        { "textmode 80x50" }


  {--- planar MODE12h & MODEX --- }
   Set_Mode12h_640x480c16;
  { Set_ModeX_320x240c256; }


  {--- Esilasketut Sini/kosi taulut --- }
(*
for a := 0 to 255 do
 begin
    sintable[a] := Round(128 + 127 * Sin(a * Pi / 128));
    costable[a] := Round(128 + 127 * Cos(a * Pi / 128));
 end;
*)
  for urho2 := 0 to 255 do begin { vaikka textmode plasmalle }
    sini_kekkonen16[urho2] := round(7.5 + 7.5 * sin(urho2 * Pi / 128));
    { 0 - 15}
  end;

  { Esimerkki t√§ytt√§misest√§ }
for a := 0 to 255 do
begin
  sintable[a] := Round(sin(a * Pi / 128) * 256);
  costable[a] := Round(cos(a * Pi / 128) * 256);
  { 90 asteen vaihesiirto = pystysuuntainen vektori }
  sin2table[a] := Round(sin((a + 64) * Pi / 128) * 256);
  cos2table[a] := Round(cos((a + 64) * Pi / 128) * 256);
end;

{ lasketaan lisaa }
 writeln('vartu viikko..');
  for y:=0 to 199 do for x:=0 to 319 do
   begin
    texture_320x200^[y*320+x]:=round(sqrt(longINT(x-159)*(x-159) + longINT(y-99)*(y-99)));
   end;



  { --- Muza --- }
  InitMusic('amanitadream.xm');

{Set_IBM_Text_Palette;} { good old default ibm 16c palette }




{ HUOM! Muista linuxissa kirjaimien koko! }


{ EFEKTI 1 PLANAR TEST }

    { how to use planar's }
    c:=1;

    for a:=0 to 15 do setpal16(a,a*17,a*17,a*17); { 15*17=255 }

    repeat
     for y:=0 to 479 do for x:=0 to 639 do begin
{      planar_chunky_buffer^[y * 640 + x] := ((y + x + c)div 8) and 15;}
      planar_chunky_buffer^[y * 640 + x] := ((y*x) shr 4*c) and 15;
    end;

    inc(c);
    retrace;
    { 2. Ajetaan aito C2P muunnos virtuaalisille bittitasoille }
    Convert_Chunky_To_Planar12h(planar_chunky_buffer, planar_vs1);

   { 3. Render√∂id√§√§n planaarinen muisti ruudulle }
    Render_Planar12h_To_SDL(planar_vs1);

    SDL_PollEvent(@event);

    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
until ((current_order = 2) and (current_row >= 0)) or
      (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);




{ EFEKTI 2 }

Set_640x400c256;


{ Open video file }
{  Assign(videofile, 'OPPEN.DAT');}
  Assign(videofile, 'heimer.dat');
{  Assign(videofile, 'viteo1.dat');}
  {$I-}
  Reset(videofile, 1);
  {$I+}
  if IOResult <> 0 then
  begin
    Writeln('Video tiedosto ei toimi tai hukkunut. ');
    Halt(1);
  end;


  FillChar(video_vs1^, 4000, 0);
  FillChar(video_vs2^, 4000, 0);

  { Read header }
  BlockRead(videofile, header, 8);


  { Play loop }
  frame := 0;


  repeat
   LoadFrame(frame,video_vs1);

    { Muunnetaan 80x50 ruutu merkkipohjaisesti 640x400 puskuriin }
    { eka boolean  dither true / false. Toinen on luetaanko merkki vai kirkkaus }
{    konvertoi_80x50_to_640x400_merkeilla(video_vs1, txt_vs1,true,true);}

   txt_flip_80x50_640x400(video_vs1,txt_vs1,false);

    { Piirret‰‰n puskuri ruudulle SDL2:n kautta }
    flip_txt_to_sdl(txt_vs1);

{     flip_80x50_to_sdl(video_vs1,false);}

    Inc(frame);
    if frame >= header.framecount then
      frame := 0;

    SDL_Delay(50);
    SDL_PollEvent(@event);

    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
until ((current_order = 6) and (current_row >= 0)) or
      (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);


{until (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);}

  Close(videofile); { videon sulkeminen }






{ EFEKTI 3 DOS CALCPAL VERSIO --> dossissa pakattu textmodelle oleva video. }


Set_IBM_Text_Palette(true); { ibm vakiopaletti }


 { Open video file }
  Assign(videofile, 'OPPEN.DAT');
{  Assign(videofile, 'heimer.dat');}
{  Assign(videofile, 'viteo1.dat');}
  {$I-}
  Reset(videofile, 1);
  {$I+}
  if IOResult <> 0 then
  begin
    Writeln('Video tiedosto ei toimi tai hukkunut. ');
    Halt(1);
  end;


  FillChar(dos_video_vs1^, 8000, 0);
  FillChar(dos_video_vs2^, 8000, 0);

  { Read header }
  BlockRead(videofile, header, 8);


  { Play loop }
  frame := 0;


  repeat
   LoadFrame_dos(frame,dos_video_vs1);

    { Muunnetaan 80x50 ruutu merkkipohjaisesti 640x400 puskuriin }
    { eka boolean  dither true / false. Toinen on luetaanko merkki vai kirkkaus }
    konvertoi_80x50_to_640x400_merkeilla(dos_video_vs1, txt_vs1,false,false);

    { flippaa SDL2 }
    flip_txt_to_sdl(txt_vs1);


    Inc(frame);
    if frame >= header.framecount then
      frame := 0;

    SDL_Delay(50);
    SDL_PollEvent(@event);

    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
until ((current_order = 10) and (current_row >= 0)) or
      (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);

{until (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);}

  Close(videofile); { videon sulkeminen }






{ EFEKTI 4 --- LUT-taulukon TESTI.. }

  Set_320x200c256;  { 13h mode }


  for a:=0 to 255 do pal(a,a,a,a);

repeat

     for y:=0 to 199 do for x:=0 to 319 do
      begin
       vs1^[y*320+x]:=texture_320x200^[y*320+x]+c;
      end;
    inc(c);


     SDL_Delay(50);
     flip_320x200_to_sdl(vs1,false);

  SDL_PollEvent(@event);

    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
until ((current_order = 12) and (current_row >= 0)) or
      (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);






{ EFEKTI 5 }
  Set_SVGA_800x600c256;    { SVGA 800x600 }


    c:=1;

    for a:=0 to 255 do pal(a,a,a,a);

    repeat
     for y:=0 to 599 do for x:=0 to 799 do begin
{      planar_chunky_buffer^[y * 640 + x] := ((y + x + c)div 8) and 15;}
      svga_vs1^[y * 800 + x] := ((y*x) shr 4*c);
    end;

    inc(c);

    retrace;

    flip_800x600_to_sdl(svga_vs1,true);


    SDL_PollEvent(@event);

    current_order := openmpt_module_get_current_order(openmpt_mod);
    current_row := openmpt_module_get_current_row(openmpt_mod);
until ((current_order = 14) and (current_row >= 0)) or
      (SDL_GetKeyboardState(nil)[SDL_SCANCODE_ESCAPE] <> 0);



{ --- TestiDemon paska loppui jo.. --- }

  // Siivous
  CloseMusic;

{  Freemem 13h  }
  FreeMem(vs1,65536);
  FreeMem(vs2,65536);
  FreeMem(vs3,65536);
  FreeMem(vs4,65536);
  FreeMem(vs5,65536);
  FreeMem(vs6,65536);

{  Freemem txtmode 80x50 }
  FreeMem(txt_vs1,256000);
  FreeMem(txt_vs2,256000);
  FreeMem(txt_vs3,256000);
  FreeMem(txt_vs4,256000);

{  Freemem SVGA 800x600 }
  FreeMem(svga_vs1, 480000);
  FreeMem(svga_vs2, 480000);

{  Freemem video & 80x50 jutut }
  FreeMem(video_vs1,4000);
  FreeMem(video_vs2,4000);
  FreeMem(dos_video_vs1,8000);
  FreeMem(dos_video_vs2,8000);

{  Freemem Mode12h }
  FreeMem(planar_vs1);
  FreeMem(planar_vs2);
  FreeMem(planar_chunky_buffer,307200);

{  Freemem ModeX }
  FreeMem(modex_vs1, 76800);
  FreeMem(modex_vs2, 76800);

{  Esilasketut }
  FreeMem(texture_320x200, 64000);

{ - }


  SDL_DestroyTexture(texture);
  SDL_DestroyRenderer(renderer);
  SDL_DestroyWindow(window);
  SDL_Quit;

  WriteLn('');
  WriteLn('This is real shit...');
end.


