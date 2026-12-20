{ ohsPluginFramework - what plugins put on the clipboard (level 4), the host side.

  A host sets TOhsUIRegistry.OnClipboard to a method that calls OhsPutClipboard. That puts the formats of
  an IOhsClipboardData on the clipboard of Windows: EMF, SVG, PNG, PDF and text as they are, and a PNG also
  as a bitmap, over white, for programs that take nothing else. Next to an EMF a PNG goes as a bitmap only:
  Office would take the PNG before the vector picture. On other systems it says it cannot. }
unit ohs.plugin.clipboard;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
  {$INTERFACES COM}
{$ENDIF}

interface

uses
  Classes, SysUtils, ohs.plugin.api, ohs.plugin.helpers;

// '' when done, otherwise why not. The formats it does not know are left out.
function OhsPutClipboard(const aData: IOhsClipboardData): string;
// A PNG as a bitmap without a file header (CF_DIB), over white; nil when it is none
function OhsDibOfPng(const aPng: TOhsBytes): TOhsBytes;

implementation

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  FPImage, FPReadPNG;

function OhsDibOfPng(const aPng: TOhsBytes): TOhsBytes;
const
  cHeaderSize = 40;
var
  lStream: TMemoryStream;
  lImage: TFPMemoryImage;
  lReader: TFPReaderPNG;
  lColor: TFPColor;
  lLine, lSize, x, y, p: Integer;

  procedure Put(aAt, aBytes, aValue: Integer);
  var
    i: Integer;
  begin
    for i:=0 to aBytes-1 do
      Result[aAt+i]:=(aValue shr (8*i)) and $FF;
  end;

  // Over white, 16 bits to 8
  function Part(aValue: Word): Byte;
  begin
    Result:=(aValue*Int64(lColor.Alpha)+$FFFF*Int64($FFFF-lColor.Alpha)) div $FFFF shr 8;
  end;

begin
  Result:=nil;
  if Length(aPng)=0 then
    Exit;
  lStream:=TMemoryStream.Create;
  lImage:=TFPMemoryImage.Create(0,0);
  lReader:=TFPReaderPNG.Create;
  try
    lStream.WriteBuffer(aPng[0],Length(aPng));
    lStream.Position:=0;
    try
      lImage.LoadFromStream(lStream,lReader);
    except
      Exit;
    end;
    lLine:=(lImage.Width*3+3) div 4*4;
    lSize:=lLine*lImage.Height;
    SetLength(Result,cHeaderSize+lSize);
    FillChar(Result[0],Length(Result),0);
    Put(0,4,cHeaderSize);
    Put(4,4,lImage.Width);
    Put(8,4,lImage.Height);
    Put(12,2,1);
    Put(14,2,24);
    Put(20,4,lSize);
    for y:=0 to lImage.Height-1 do
    begin
      // The bottom row first
      p:=cHeaderSize+(lImage.Height-1-y)*lLine;
      for x:=0 to lImage.Width-1 do
      begin
        lColor:=lImage.Colors[x,y];
        Result[p]:=Part(lColor.Blue);
        Result[p+1]:=Part(lColor.Green);
        Result[p+2]:=Part(lColor.Red);
        Inc(p,3);
      end;
    end;
  finally
    lReader.Free;
    lImage.Free;
    lStream.Free;
  end;
end;

{$IFDEF WINDOWS}
type
  TClipItem = record
    Format: UINT;
    Handle: THandle;
    Emf: Boolean;
  end;
  TClipItems = array of TClipItem;

function GlobalOf(const aBytes: TOhsBytes; aZeroes: Integer): THandle;
var
  p: PByte;
begin
  Result:=GlobalAlloc(GMEM_MOVEABLE or GMEM_ZEROINIT,Length(aBytes)+aZeroes);
  if Result=0 then
    Exit;
  p:=GlobalLock(Result);
  if aBytes<>nil then
    Move(aBytes[0],p^,Length(aBytes));
  GlobalUnlock(Result);
end;

function WideBytes(const aText: TOhsBytes): TOhsBytes;
var
  lText: UTF8String;
  lWide: UnicodeString;
begin
  SetString(lText,PAnsiChar(@aText[0]),Length(aText));
  lWide:=UTF8Decode(lText);
  Result:=nil;
  SetLength(Result,Length(lWide)*2);
  if lWide<>'' then
    Move(lWide[1],Result[0],Length(Result));
end;

procedure AddItem(var aItems: TClipItems; aFormat: UINT; aHandle: THandle; aEmf: Boolean = False);
begin
  if (aFormat=0) or (aHandle=0) then
    Exit;
  SetLength(aItems,Length(aItems)+1);
  aItems[High(aItems)].Format:=aFormat;
  aItems[High(aItems)].Handle:=aHandle;
  aItems[High(aItems)].Emf:=aEmf;
end;

procedure FreeItem(const aItem: TClipItem);
begin
  if aItem.Emf then
    DeleteEnhMetaFile(aItem.Handle)
  else
    GlobalFree(aItem.Handle);
end;

// aBytes of the format aFormat as Windows takes them
procedure AddFormat(var aItems: TClipItems; const aFormat: string; const aBytes: TOhsBytes; aHasEmf: Boolean);
var
  lDib: TOhsBytes;
begin
  if aFormat=OHS_CLIP_TEXT then
    AddItem(aItems,CF_UNICODETEXT,GlobalOf(WideBytes(aBytes),2))
  else if aFormat=OHS_CLIP_EMF then
    AddItem(aItems,CF_ENHMETAFILE,SetEnhMetaFileBits(Length(aBytes),PChar(@aBytes[0])),True)
  else if aFormat=OHS_CLIP_SVG then
    AddItem(aItems,RegisterClipboardFormatA('image/svg+xml'),GlobalOf(aBytes,1))
  else if aFormat=OHS_CLIP_PDF then
    AddItem(aItems,RegisterClipboardFormatA('Portable Document Format'),GlobalOf(aBytes,0))
  else if aFormat=OHS_CLIP_PNG then
  begin
    if not aHasEmf then
      AddItem(aItems,RegisterClipboardFormatA('PNG'),GlobalOf(aBytes,0));
    lDib:=OhsDibOfPng(aBytes);
    if lDib<>nil then
      AddItem(aItems,CF_DIB,GlobalOf(lDib,0));
  end;
end;

function OhsPutClipboard(const aData: IOhsClipboardData): string;
var
  lItems: TClipItems;
  lBytes: TOhsBytes;
  lData: Pointer;
  i, lSize, lTries: Integer;
  lHasEmf: Boolean;
begin
  Result:='';
  if aData=nil then
    Exit('there is nothing to copy');
  lItems:=nil;
  lHasEmf:=False;
  for i:=0 to aData.GetFormatCount-1 do
    lHasEmf:=lHasEmf or SameText(OhsStr(aData.GetFormat(i)),OHS_CLIP_EMF);
  for i:=0 to aData.GetFormatCount-1 do
  begin
    lData:=nil;
    lSize:=0;
    if not aData.GetData(i,lData,lSize) or (lData=nil) or (lSize<=0) then
      Continue;
    lBytes:=nil;
    SetLength(lBytes,lSize);
    Move(lData^,lBytes[0],lSize);
    AddFormat(lItems,LowerCase(OhsStr(aData.GetFormat(i))),lBytes,lHasEmf);
  end;
  if lItems=nil then
    Exit('there is no format the clipboard takes');
  // Another program may have it open for a moment
  lTries:=0;
  while not OpenClipboard(0) do
  begin
    Inc(lTries);
    if lTries>20 then
    begin
      for i:=0 to High(lItems) do
        FreeItem(lItems[i]);
      Exit('another program uses the clipboard');
    end;
    Sleep(10);
  end;
  try
    EmptyClipboard;
    for i:=0 to High(lItems) do
      // The clipboard owns what it took
      if SetClipboardData(lItems[i].Format,lItems[i].Handle)=0 then
      begin
        Result:='the clipboard did not take all formats';
        FreeItem(lItems[i]);
      end;
  finally
    CloseClipboard;
  end;
end;
{$ELSE}
function OhsPutClipboard(const aData: IOhsClipboardData): string;
begin
  Result:='pictures cannot be copied to the clipboard on this system';
end;
{$ENDIF}

end.
