{ ohsPluginFramework - display lists of drawings (level 3).

  A drawing is a text of one primitive a line (see Drawings in ohs.plugin.api): what a
  plugin hands OHS_CTRL_DRAWING, and IOhsPrintSource for each page. TOhsDrawingBuilder
  writes one; OhsParseDrawing reads one back into records, which a host draws
  (ohs.plugin.fresnel.drawing) and OhsDrawingHit finds the primitive under a point of.
  No user interface here. }
unit ohs.plugin.drawing;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
{$ENDIF}

interface

uses
  SysUtils, Math;

type
  TOhsDrawKind = (odkRect, odkLine, odkPoly, odkText);
  TOhsDrawAlign = (odaLeft, odaCenter, odaRight);

  // One primitive; lengths in millimetres from the top left.
  TOhsDrawItem = record
    Kind: TOhsDrawKind;
    Id: string;
    X, Y: Double;        // rect: its top left; line: its start; text: its anchor (y the top)
    W, H: Double;        // rect: its size
    X2, Y2: Double;      // line: its end
    Fill: string;        // rect: the fill, '' for none
    Color: string;       // rect: the stroke, '' for none; line, poly and text: the colour
    Width: Double;       // line and poly: the width of the line
    Points: array of Double; // poly: x and y after each other
    Size: Double;        // text: in points
    Align: TOhsDrawAlign;
    Bold: Boolean;
    Text: string;
  end;

  TOhsDrawing = record
    Width, Height: Double;
    Items: array of TOhsDrawItem;
  end;

  { Writes a display list. }
  TOhsDrawingBuilder = class
  private
    FText: string;
    FWidth, FHeight: Double;
    procedure Add(const aLine: string);
  public
    constructor Create(aWidth, aHeight: Double);
    procedure Rect(const aId: string; aX, aY, aWidth, aHeight: Double; const aFill: string;
      const aStroke: string = '');
    procedure Line(const aId: string; aX1, aY1, aX2, aY2: Double; const aColor: string;
      aWidth: Double = 0.25);
    // aPoints: x and y after each other
    procedure Poly(const aId: string; const aPoints: array of Double; const aColor: string;
      aWidth: Double = 0.35);
    procedure Text(const aId: string; aX, aY, aSize: Double; const aColor: string;
      const aText: string; aAlign: TOhsDrawAlign = odaLeft; aBold: Boolean = False);
    // The display list
    function AsText: string;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
  end;

// A number as a display list has it: a point for decimals, at most 3 of them.
function OhsDrawNumber(aValue: Double): string;
// The display list aText as records; lines it cannot read are left out.
function OhsParseDrawing(const aText: string): TOhsDrawing;
// The id of the primitive at aX, aY (millimetres) with an id, the last drawn first; '' for none.
// Lines and polylines count within aSlack of them.
function OhsDrawingHit(const aDrawing: TOhsDrawing; aX, aY: Double; aSlack: Double = 1): string;
// The height of text of aSize points, in millimetres.
function OhsTextHeightMM(aSize: Double): Double;

implementation

const
  cPointMM = 25.4/72;

var
  GPoint: TFormatSettings;

function OhsDrawNumber(aValue: Double): string;
begin
  if IsNan(aValue) or IsInfinite(aValue) then
    aValue:=0;
  Result:=FormatFloat('0.###',aValue,GPoint);
end;

function OhsTextHeightMM(aSize: Double): Double;
begin
  Result:=aSize*cPointMM*1.2;
end;

function Clean(const aText: string): string;
var
  i: Integer;
begin
  Result:=aText;
  for i:=1 to Length(Result) do
    if Result[i] in [#9,#10,#13] then
      Result[i]:=' ';
end;

{ TOhsDrawingBuilder }

constructor TOhsDrawingBuilder.Create(aWidth, aHeight: Double);
begin
  inherited Create;
  FWidth:=aWidth;
  FHeight:=aHeight;
  FText:='size'#9+OhsDrawNumber(aWidth)+#9+OhsDrawNumber(aHeight);
end;

procedure TOhsDrawingBuilder.Add(const aLine: string);
begin
  FText:=FText+#10+aLine;
end;

procedure TOhsDrawingBuilder.Rect(const aId: string; aX, aY, aWidth, aHeight: Double;
  const aFill: string; const aStroke: string);
begin
  Add('rect'#9+Clean(aId)+#9+OhsDrawNumber(aX)+#9+OhsDrawNumber(aY)+#9+OhsDrawNumber(aWidth)+#9
    +OhsDrawNumber(aHeight)+#9+Clean(aFill)+#9+Clean(aStroke));
end;

procedure TOhsDrawingBuilder.Line(const aId: string; aX1, aY1, aX2, aY2: Double; const aColor: string;
  aWidth: Double);
begin
  Add('line'#9+Clean(aId)+#9+OhsDrawNumber(aX1)+#9+OhsDrawNumber(aY1)+#9+OhsDrawNumber(aX2)+#9
    +OhsDrawNumber(aY2)+#9+Clean(aColor)+#9+OhsDrawNumber(aWidth));
end;

procedure TOhsDrawingBuilder.Poly(const aId: string; const aPoints: array of Double; const aColor: string;
  aWidth: Double);
var
  lPoints: string;
  i: Integer;
begin
  lPoints:='';
  for i:=0 to High(aPoints) do
  begin
    if i>0 then
      lPoints:=lPoints+' ';
    lPoints:=lPoints+OhsDrawNumber(aPoints[i]);
  end;
  Add('poly'#9+Clean(aId)+#9+Clean(aColor)+#9+OhsDrawNumber(aWidth)+#9+lPoints);
end;

procedure TOhsDrawingBuilder.Text(const aId: string; aX, aY, aSize: Double; const aColor: string;
  const aText: string; aAlign: TOhsDrawAlign; aBold: Boolean);
const
  cAligns: array[TOhsDrawAlign] of string = ('l', 'c', 'r');
  cBold: array[Boolean] of string = ('0', '1');
begin
  Add('text'#9+Clean(aId)+#9+OhsDrawNumber(aX)+#9+OhsDrawNumber(aY)+#9+OhsDrawNumber(aSize)+#9
    +Clean(aColor)+#9+cAligns[aAlign]+#9+cBold[aBold]+#9+Clean(aText));
end;

function TOhsDrawingBuilder.AsText: string;
begin
  Result:=FText;
end;

{ Reading }

function Fields(const aLine: string): TArray<string>;
var
  lStart, i, n: Integer;
begin
  Result:=nil;
  n:=0;
  lStart:=1;
  for i:=1 to Length(aLine)+1 do
    if (i>Length(aLine)) or (aLine[i]=#9) then
    begin
      SetLength(Result,n+1);
      Result[n]:=Copy(aLine,lStart,i-lStart);
      Inc(n);
      lStart:=i+1;
    end;
end;

function Num(const aText: string; out aValue: Double): Boolean;
begin
  Result:=TryStrToFloat(Trim(aText),aValue,GPoint) and not IsNan(aValue) and not IsInfinite(aValue);
end;

function ReadItem(const f: TArray<string>; out aItem: TOhsDrawItem): Boolean;
var
  lParts: TArray<string>;
  lPoints: string;
  i, n, lStart: Integer;
  v: Double;
begin
  Result:=False;
  aItem:=Default(TOhsDrawItem);
  if Length(f)<2 then
    Exit;
  aItem.Id:=f[1];
  if (f[0]='rect') and (Length(f)>=6) then
  begin
    aItem.Kind:=odkRect;
    if not (Num(f[2],aItem.X) and Num(f[3],aItem.Y) and Num(f[4],aItem.W) and Num(f[5],aItem.H)) then
      Exit;
    if Length(f)>6 then
      aItem.Fill:=f[6];
    if Length(f)>7 then
      aItem.Color:=f[7];
    Result:=True;
  end
  else if (f[0]='line') and (Length(f)>=7) then
  begin
    aItem.Kind:=odkLine;
    if not (Num(f[2],aItem.X) and Num(f[3],aItem.Y) and Num(f[4],aItem.X2) and Num(f[5],aItem.Y2)) then
      Exit;
    aItem.Color:=f[6];
    aItem.Width:=0.25;
    if Length(f)>7 then
      Num(f[7],aItem.Width);
    Result:=True;
  end
  else if (f[0]='poly') and (Length(f)>=5) then
  begin
    aItem.Kind:=odkPoly;
    aItem.Color:=f[2];
    if not Num(f[3],aItem.Width) then
      aItem.Width:=0.35;
    lPoints:=f[4]+' ';
    lParts:=nil;
    n:=0;
    lStart:=1;
    for i:=1 to Length(lPoints) do
      if lPoints[i]=' ' then
      begin
        if i>lStart then
        begin
          SetLength(lParts,n+1);
          lParts[n]:=Copy(lPoints,lStart,i-lStart);
          Inc(n);
        end;
        lStart:=i+1;
      end;
    if (n<4) or Odd(n) then
      Exit;
    SetLength(aItem.Points,n);
    for i:=0 to n-1 do
    begin
      if not Num(lParts[i],v) then
        Exit;
      aItem.Points[i]:=v;
    end;
    Result:=True;
  end
  else if (f[0]='text') and (Length(f)>=9) then
  begin
    aItem.Kind:=odkText;
    if not (Num(f[2],aItem.X) and Num(f[3],aItem.Y) and Num(f[4],aItem.Size)) then
      Exit;
    aItem.Color:=f[5];
    if f[6]='c' then
      aItem.Align:=odaCenter
    else if f[6]='r' then
      aItem.Align:=odaRight
    else
      aItem.Align:=odaLeft;
    aItem.Bold:=f[7]='1';
    aItem.Text:=f[8];
    for i:=9 to High(f) do
      aItem.Text:=aItem.Text+' '+f[i];
    Result:=True;
  end;
end;

function OhsParseDrawing(const aText: string): TOhsDrawing;
var
  lStart, i, n: Integer;
  lLine: string;
  f: TArray<string>;
  lItem: TOhsDrawItem;
  w, h: Double;
begin
  Result:=Default(TOhsDrawing);
  n:=0;
  lStart:=1;
  for i:=1 to Length(aText)+1 do
    if (i>Length(aText)) or (aText[i]=#10) then
    begin
      lLine:=Copy(aText,lStart,i-lStart);
      lStart:=i+1;
      if (lLine<>'') and (lLine[Length(lLine)]=#13) then
        SetLength(lLine,Length(lLine)-1);
      if lLine='' then
        Continue;
      f:=Fields(lLine);
      if f[0]='size' then
      begin
        if (Length(f)>=3) and Num(f[1],w) and Num(f[2],h) and (w>0) and (h>0) then
        begin
          Result.Width:=w;
          Result.Height:=h;
        end;
        Continue;
      end;
      if not ReadItem(f,lItem) then
        Continue;
      if Length(Result.Items)<=n then
        SetLength(Result.Items,n*2+16);
      Result.Items[n]:=lItem;
      Inc(n);
    end;
  SetLength(Result.Items,n);
end;

function DistanceToSegment(aX, aY, x1, y1, x2, y2: Double): Double;
var
  dx, dy, t: Double;
begin
  dx:=x2-x1;
  dy:=y2-y1;
  if (dx=0) and (dy=0) then
    Exit(Hypot(aX-x1,aY-y1));
  t:=EnsureRange(((aX-x1)*dx+(aY-y1)*dy)/(dx*dx+dy*dy),0,1);
  Result:=Hypot(aX-(x1+t*dx),aY-(y1+t*dy));
end;

function OhsDrawingHit(const aDrawing: TOhsDrawing; aX, aY: Double; aSlack: Double): string;
var
  i, j: Integer;
  lLeft, lWidth, lHeight: Double;
begin
  Result:='';
  for i:=High(aDrawing.Items) downto 0 do
    with aDrawing.Items[i] do
    begin
      if Id='' then
        Continue;
      case Kind of
        odkRect:
          if (aX>=Math.Min(X,X+W)) and (aX<=Math.Max(X,X+W)) and (aY>=Math.Min(Y,Y+H)) and (aY<=Math.Max(Y,Y+H)) then
            Exit(Id);
        odkLine:
          if DistanceToSegment(aX,aY,X,Y,X2,Y2)<=aSlack then
            Exit(Id);
        odkPoly:
          begin
            j:=0;
            while j+3<=High(Points) do
            begin
              if DistanceToSegment(aX,aY,Points[j],Points[j+1],Points[j+2],Points[j+3])<=aSlack then
                Exit(Id);
              Inc(j,2);
            end;
          end;
        odkText:
          begin
            // An estimate: half the height a character.
            lHeight:=OhsTextHeightMM(Size);
            lWidth:=Length(Text)*Size*cPointMM*0.55;
            case Align of
              odaCenter: lLeft:=X-lWidth/2;
              odaRight: lLeft:=X-lWidth;
            else
              lLeft:=X;
            end;
            if (aX>=lLeft) and (aX<=lLeft+lWidth) and (aY>=Y) and (aY<=Y+lHeight) then
              Exit(Id);
          end;
      end;
    end;
end;

initialization
  GPoint:=DefaultFormatSettings;
  GPoint.DecimalSeparator:='.';
  GPoint.ThousandSeparator:=#0;
end.
