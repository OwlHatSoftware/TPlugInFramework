{ ohsPluginFramework - scenes for canvases (level 4).

  TOhsSceneBuilder writes a scene, or the changes to one, for OHS_CTRL_CANVAS and for pages
  (IOhsScenePages); see Canvases in ohs.plugin.api for what a scene holds. Its shapes cover most
  drawings; Shape takes any other as OHSCADSys' JSON. A plugin that has OHSCADSys itself may write
  all its shapes that way.

    lScene:=TOhsSceneBuilder.Create(True);
    lScene.Layer('content');
    lScene.Style('bar','#1F3864',0.18,'#8FB4E3');
    lScene.BeginItem('e1','content');
    lScene.Rect('bar',0,0,40,6);
    lScene.EndItem;
    lCanvas.SetScene(POhsChar(UTF8String(lScene.AsText)));

  Besides: the lines of IOhsCanvas.SetOverlay and ShowMenu, and the events of a canvas as a record,
  both written and read, for the plugin and for the host. Lengths are in drawing units, y going up.
  No user interface here. }
unit ohs.plugin.scene;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
{$ENDIF}

interface

uses
  SysUtils, Classes, ohs.plugin.drawing;

type
  TOhsPoint = record
    X, Y: Double;
  end;

  TOhsSceneBuilder = class
  private
    FWhole: Boolean;
    FSettings: string;
    FLayers: string;
    FStyles: string;
    FRemoved: string;
    FLinks: string;
    // The items, with room to grow: a scene may be megabytes
    FItems: string;
    FUsed: Integer;
    FShapes: Integer;   // of the item being written
    FInItem: Boolean;
    FHasShapes: Boolean;  // its list of them is begun
    FBefore: Integer;   // FUsed before the last item, its comma included
    FStart: Integer;    // FUsed where that item starts
    procedure Put(const aText: string);
    procedure BeginShapes;
    procedure PutPoints(const aPoints: array of TOhsPoint);
    procedure AddStyle(const aId, aPen: string; aWeightMm: Double; const aPattern, aBrush: string);
  public
    // aWhole: the scene takes over from the one shown; otherwise only what is written here changes
    constructor Create(aWhole: Boolean);
    // From the back to the front
    procedure Layer(const aId: string; aLocked: Boolean = False; aHidden: Boolean = False);
    // Colours as #RRGGBB, or #AARRGGBB with the opacity first; aFill '' for none. aPattern: '' for
    // an unbroken line, '10' dots, '1110' dashes, '111010' dashes and dots, '11101010' a dash and two
    // dots; any other is the nearest of these. aPen is also the colour of text.
    procedure Style(const aId, aPen: string; aWeightMm: Double = 0; const aFill: string = '';
      const aPattern: string = '');
    procedure GradientStyle(const aId, aPen: string; aWeightMm: Double; const aFill, aFill2: string;
      aVertical: Boolean = True);
    // aHatch: horizontal, vertical, fDiagonal, bDiagonal, cross or diagCross
    procedure HatchStyle(const aId, aPen: string; aWeightMm: Double; const aColor, aHatch: string);
    procedure Page(aLeft, aBottom, aWidth, aHeight: Double);
    procedure NoPage;
    procedure Rulers(aShow: Boolean);
    // True: the left button moves the view where there is no item
    procedure Pan(aLeftButton: Boolean);
    procedure BeginItem(const aId, aLayer: string; aZ: Integer = 0; const aGrips: string = '');
    // The item begun is cut off at this box; call it before its first shape
    procedure Clip(aLeft, aBottom, aRight, aTop: Double);
    procedure EndItem;
    // What the item ended last says: an item that says the same as before need not be sent again...
    function LastItem: string;
    // ... and is taken out of the scene by this. Its styles stay.
    procedure DropLastItem;
    procedure Remove(const aId: string);
    // A box that leads to aUrl, in the PDF of a page
    procedure Link(aLeft, aBottom, aRight, aTop: Double; const aUrl: string);
    // Shapes of the item begun
    procedure Rect(const aStyle: string; aLeft, aBottom, aWidth, aHeight: Double);
    procedure Polygon(const aStyle: string; const aPoints: array of TOhsPoint);
    procedure Polyline(const aStyle: string; const aPoints: array of TOhsPoint);
    procedure Ellipse(const aStyle: string; aLeft, aBottom, aWidth, aHeight: Double; aFilled: Boolean = True);
    // A line of text (or more, with aWrap) in a box, half way its height; aSize is the height of
    // the letters in drawing units
    procedure Text(const aStyle: string; aLeft, aBottom, aWidth, aHeight, aSize: Double;
      const aText: string; aAlign: TOhsDrawAlign = odaLeft; aBold: Boolean = False; aWrap: Boolean = False;
      const aFont: string = 'Arial');
    // A shape of OHSCADSys as it writes it (CADSysObjectToJSON): a JSON object
    procedure Shape(const aStyle, aJson: string);
    function AsText: string;
  end;

  TOhsCanvasAction = (ocaNone, ocaDown, ocaMove, ocaUp, ocaHover, ocaKey, ocaWheel, ocaDblClick, ocaContext,
    ocaMenu);
  TOhsCanvasKey = (ockShift, ockCtrl, ockAlt, ockMeta);
  TOhsCanvasKeys = set of TOhsCanvasKey;

  // What happened on a canvas
  TOhsCanvasEvent = record
    Action: TOhsCanvasAction;
    Item, Grip: string;
    X, Y: Double;
    Button: string;     // left, middle or right
    Keys: TOhsCanvasKeys;
    Value: string;      // the key, the notches of the wheel or the id of the menu item
  end;

  // A mark over a scene
  TOhsMarkKind = (omkGuideH, omkGuideV, omkSnap, omkBand, omkText);
  TOhsMark = record
    Kind: TOhsMarkKind;
    X, Y, X2, Y2: Double;
    Text: string;
  end;
  TOhsMarks = array of TOhsMark;

  TOhsMenuLine = record
    Id, Caption: string;  // both '' for a divider
    Checked, Enabled: Boolean;
  end;
  TOhsMenuLines = array of TOhsMenuLine;

function OhsPoint(aX, aY: Double): TOhsPoint;
// aText between quotes, as JSON has it
function OhsJsonText(const aText: string): string;

function OhsCanvasEventText(const aEvent: TOhsCanvasEvent): string;
// GetText of a canvas after an event; ocaNone when it cannot be read
function OhsParseCanvasEvent(const aText: string): TOhsCanvasEvent;

// Lines for IOhsCanvas.SetOverlay, each with its line end
function OhsGuideMark(aVertical: Boolean; aAt: Double): string;
function OhsSnapMark(aX, aY: Double): string;
function OhsBandMark(aX1, aY1, aX2, aY2: Double): string;
function OhsTextMark(aX, aY: Double; const aText: string): string;
// Lines that cannot be read are left out
function OhsParseMarks(const aText: string): TOhsMarks;

// Lines for IOhsCanvas.ShowMenu, each with its line end
function OhsMenuItem(const aId, aCaption: string; aEnabled: Boolean = True; aChecked: Boolean = False): string;
function OhsMenuDivider: string;
function OhsParseMenu(const aText: string): TOhsMenuLines;

implementation

const
  cActions: array[TOhsCanvasAction] of string = ('','down','move','up','hover','key','wheel','dblclick','context',
    'menu');
  cKeys: array[TOhsCanvasKey] of string = ('shift','ctrl','alt','meta');

function OhsPoint(aX, aY: Double): TOhsPoint;
begin
  Result.X:=aX;
  Result.Y:=aY;
end;

function OhsJsonText(const aText: string): string;
var
  i, n: Integer;
  c: Char;

  procedure Add(const aPart: string);
  var
    j: Integer;
  begin
    for j:=1 to Length(aPart) do
    begin
      Inc(n);
      Result[n]:=aPart[j];
    end;
  end;

begin
  // At most \u00xx a character
  SetLength(Result,Length(aText)*6+2);
  n:=0;
  Add('"');
  for i:=1 to Length(aText) do
  begin
    c:=aText[i];
    case c of
      '"':  Add('\"');
      '\':  Add('\\');
      #9:   Add('\t');
      #10:  Add('\n');
      #13:  Add('\r');
    else
      if c<' ' then
        Add('\u'+IntToHex(Ord(c),4))
      else
      begin
        Inc(n);
        Result[n]:=c;
      end;
    end;
  end;
  Add('"');
  SetLength(Result,n);
end;

function BoolText(aValue: Boolean): string;
begin
  if aValue then
    Result:='true'
  else
    Result:='false';
end;

// #RRGGBB as OHSCADSys has it, with the opacity first
function ColourText(const aColour: string): string;
begin
  if (Length(aColour)=7) and (aColour[1]='#') then
    Result:=OhsJsonText('#FF'+Copy(aColour,2,6))
  else
    Result:=OhsJsonText(aColour);
end;

function NumberOf(const aText: string; out aValue: Double): Boolean;
var
  lCode: Integer;
begin
  Val(Trim(aText),aValue,lCode);
  Result:=lCode=0;
end;

// aText in fields apart by #9
function Fields(const aText: string): TStringList;
var
  lRest: string;
  lTab: Integer;
begin
  Result:=TStringList.Create;
  lRest:=aText;
  repeat
    lTab:=Pos(#9,lRest);
    if lTab=0 then
      Result.Add(lRest)
    else
    begin
      Result.Add(Copy(lRest,1,lTab-1));
      Delete(lRest,1,lTab);
    end;
  until lTab=0;
end;

function LinesOf(const aText: string): TStringList;
begin
  Result:=TStringList.Create;
  Result.LineBreak:=#10;
  Result.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
end;

{ TOhsSceneBuilder }

constructor TOhsSceneBuilder.Create(aWhole: Boolean);
begin
  inherited Create;
  FWhole:=aWhole;
end;

procedure TOhsSceneBuilder.Put(const aText: string);
var
  lNeed: Integer;
begin
  lNeed:=FUsed+Length(aText);
  if lNeed>Length(FItems) then
    SetLength(FItems,lNeed*2+1024);
  if aText<>'' then
    Move(aText[1],FItems[FUsed+1],Length(aText)*SizeOf(Char));
  FUsed:=lNeed;
end;

procedure TOhsSceneBuilder.Layer(const aId: string; aLocked: Boolean; aHidden: Boolean);
begin
  if FLayers<>'' then
    FLayers:=FLayers+',';
  FLayers:=FLayers+'{"id":'+OhsJsonText(aId)+',"locked":'+BoolText(aLocked)+',"hidden":'+BoolText(aHidden)+'}';
end;

// The pen of OHSCADSys for a pattern: its own patterns draw an unbroken line
function PenStyleOf(const aPattern: string): string;
var
  i, lRuns: Integer;
begin
  lRuns:=0;
  for i:=1 to Length(aPattern) do
    if (aPattern[i]='1') and ((i=1) or (aPattern[i-1]<>'1')) then
      Inc(lRuns);
  if (lRuns=0) or (Pos('0',aPattern)=0) then
    Result:='solid'
  else if lRuns>2 then
    Result:='dashDotDot'
  else if lRuns=2 then
    Result:='dashDot'
  else if Pos('11',aPattern)>0 then
    Result:='dash'
  else
    Result:='dot';
end;

procedure TOhsSceneBuilder.AddStyle(const aId, aPen: string; aWeightMm: Double; const aPattern, aBrush: string);
var
  lPen: string;
begin
  if aPen='' then
    lPen:='{"color":"#FF000000","style":"clear"}'
  else
    lPen:='{"color":'+ColourText(aPen)+',"width":1,"style":"'+PenStyleOf(aPattern)+'","weightMM":'+OhsDrawNumber(aWeightMm)+'}';
  if FStyles<>'' then
    FStyles:=FStyles+',';
  FStyles:=FStyles+OhsJsonText(aId)+':{"pen":'+lPen+',"brush":'+aBrush+'}';
end;

procedure TOhsSceneBuilder.Style(const aId, aPen: string; aWeightMm: Double; const aFill, aPattern: string);
begin
  if aFill='' then
    AddStyle(aId,aPen,aWeightMm,aPattern,'{"color":"#FFFFFFFF","style":"clear"}')
  else
    AddStyle(aId,aPen,aWeightMm,aPattern,'{"color":'+ColourText(aFill)+',"style":"solid"}');
end;

procedure TOhsSceneBuilder.GradientStyle(const aId, aPen: string; aWeightMm: Double; const aFill, aFill2: string;
  aVertical: Boolean);
begin
  AddStyle(aId,aPen,aWeightMm,'','{"color":'+ColourText(aFill)+',"color2":'+ColourText(aFill2)
    +',"gradientVertical":'+BoolText(aVertical)+',"style":"gradient"}');
end;

procedure TOhsSceneBuilder.HatchStyle(const aId, aPen: string; aWeightMm: Double; const aColor, aHatch: string);
begin
  AddStyle(aId,aPen,aWeightMm,'','{"color":'+ColourText(aColor)+',"style":'+OhsJsonText(aHatch)+'}');
end;

procedure TOhsSceneBuilder.Page(aLeft, aBottom, aWidth, aHeight: Double);
begin
  FSettings:=FSettings+'"page":['+OhsDrawNumber(aLeft)+','+OhsDrawNumber(aBottom)+','+OhsDrawNumber(aWidth)+','
    +OhsDrawNumber(aHeight)+'],';
end;

procedure TOhsSceneBuilder.NoPage;
begin
  FSettings:=FSettings+'"page":null,';
end;

procedure TOhsSceneBuilder.Rulers(aShow: Boolean);
begin
  FSettings:=FSettings+'"rulers":'+BoolText(aShow)+',';
end;

procedure TOhsSceneBuilder.Pan(aLeftButton: Boolean);
begin
  FSettings:=FSettings+'"pan":'+BoolText(aLeftButton)+',';
end;

procedure TOhsSceneBuilder.BeginItem(const aId, aLayer: string; aZ: Integer; const aGrips: string);
begin
  if FInItem then
    EndItem;
  FBefore:=FUsed;
  if FUsed>0 then
    Put(',');
  FStart:=FUsed;
  Put('{"id":'+OhsJsonText(aId)+',"layer":'+OhsJsonText(aLayer)+',"z":'+IntToStr(aZ)+',"grips":'+OhsJsonText(aGrips));
  FHasShapes:=False;
  FShapes:=0;
  FInItem:=True;
end;

function BoxText(aLeft, aBottom, aRight, aTop: Double): string;
begin
  Result:='['+OhsDrawNumber(aLeft)+','+OhsDrawNumber(aBottom)+','+OhsDrawNumber(aRight)+','+OhsDrawNumber(aTop)+']';
end;

procedure TOhsSceneBuilder.Clip(aLeft, aBottom, aRight, aTop: Double);
begin
  if FInItem and not FHasShapes then
    Put(',"clip":'+BoxText(aLeft,aBottom,aRight,aTop));
end;

procedure TOhsSceneBuilder.Link(aLeft, aBottom, aRight, aTop: Double; const aUrl: string);
begin
  if FLinks<>'' then
    FLinks:=FLinks+',';
  FLinks:=FLinks+'{"box":'+BoxText(aLeft,aBottom,aRight,aTop)+',"url":'+OhsJsonText(aUrl)+'}';
end;

procedure TOhsSceneBuilder.BeginShapes;
begin
  if not FHasShapes then
    Put(',"shapes":[');
  FHasShapes:=True;
end;

procedure TOhsSceneBuilder.EndItem;
begin
  if FInItem then
  begin
    BeginShapes;
    Put(']}');
  end;
  FInItem:=False;
end;

function TOhsSceneBuilder.LastItem: string;
begin
  Result:=Copy(FItems,FStart+1,FUsed-FStart);
end;

procedure TOhsSceneBuilder.DropLastItem;
begin
  FUsed:=FBefore;
  FStart:=FBefore;
  FInItem:=False;
end;

procedure TOhsSceneBuilder.Remove(const aId: string);
begin
  if FRemoved<>'' then
    FRemoved:=FRemoved+',';
  FRemoved:=FRemoved+OhsJsonText(aId);
end;

procedure TOhsSceneBuilder.Shape(const aStyle, aJson: string);
var
  lStart: Integer;
begin
  lStart:=Pos('{',aJson);
  if not FInItem or (lStart=0) then
    Exit;
  BeginShapes;
  if FShapes>0 then
    Put(',');
  Inc(FShapes);
  Put('{"style":'+OhsJsonText(aStyle)+',');
  Put(Copy(aJson,lStart+1,MaxInt));
end;

procedure TOhsSceneBuilder.PutPoints(const aPoints: array of TOhsPoint);
var
  i: Integer;
begin
  Put('"points":[');
  for i:=0 to High(aPoints) do
  begin
    if i>0 then
      Put(',');
    Put('['+OhsDrawNumber(aPoints[i].X)+','+OhsDrawNumber(aPoints[i].Y)+']');
  end;
  Put(']}');
end;

procedure TOhsSceneBuilder.Polygon(const aStyle: string; const aPoints: array of TOhsPoint);
begin
  if not FInItem then
    Exit;
  Shape(aStyle,'{"type":"TPolygon2D",');
  PutPoints(aPoints);
end;

procedure TOhsSceneBuilder.Polyline(const aStyle: string; const aPoints: array of TOhsPoint);
begin
  if not FInItem then
    Exit;
  Shape(aStyle,'{"type":"TPolyline2D",');
  PutPoints(aPoints);
end;

procedure TOhsSceneBuilder.Rect(const aStyle: string; aLeft, aBottom, aWidth, aHeight: Double);
var
  lPoints: array[0..3] of TOhsPoint;
begin
  lPoints[0]:=OhsPoint(aLeft,aBottom);
  lPoints[1]:=OhsPoint(aLeft+aWidth,aBottom);
  lPoints[2]:=OhsPoint(aLeft+aWidth,aBottom+aHeight);
  lPoints[3]:=OhsPoint(aLeft,aBottom+aHeight);
  Polygon(aStyle,lPoints);
end;

procedure TOhsSceneBuilder.Ellipse(const aStyle: string; aLeft, aBottom, aWidth, aHeight: Double; aFilled: Boolean);
var
  lPoints: array[0..1] of TOhsPoint;
begin
  if not FInItem then
    Exit;
  if aFilled then
    Shape(aStyle,'{"type":"TFilledEllipse2D","curvePrecision":50,')
  else
    Shape(aStyle,'{"type":"TEllipse2D","curvePrecision":50,');
  lPoints[0]:=OhsPoint(aLeft,aBottom);
  lPoints[1]:=OhsPoint(aLeft+aWidth,aBottom+aHeight);
  PutPoints(lPoints);
end;

procedure TOhsSceneBuilder.Text(const aStyle: string; aLeft, aBottom, aWidth, aHeight, aSize: Double;
  const aText: string; aAlign: TOhsDrawAlign; aBold, aWrap: Boolean; const aFont: string);
const
  // As DrawText has them: the alignment, half way the height, one line, & as it is
  cAlign: array[TOhsDrawAlign] of Integer = ($0,$1,$2);
  cMiddle = $4;
  cWordBreak = $10;
  cSingleLine = $20;
  cNoPrefix = $800;
  cWeight: array[Boolean] of Integer = (400,700);
var
  lFlags: Integer;
  lPoints: array[0..1] of TOhsPoint;
begin
  if not FInItem then
    Exit;
  lFlags:=cAlign[aAlign] or cNoPrefix;
  if aWrap then
    lFlags:=lFlags or cWordBreak
  else
    lFlags:=lFlags or cMiddle or cSingleLine;
  Shape(aStyle,'{"type":"TText2D","text":'+OhsJsonText(aText)+',"font":{"faceName":'+OhsJsonText(aFont)
    +',"weight":'+IntToStr(cWeight[aBold])+'},"clippingFlags":'+IntToStr(lFlags)+',"height":'+OhsDrawNumber(aSize)+',');
  lPoints[0]:=OhsPoint(aLeft,aBottom);
  lPoints[1]:=OhsPoint(aLeft+aWidth,aBottom+aHeight);
  PutPoints(lPoints);
end;

function TOhsSceneBuilder.AsText: string;
begin
  if FInItem then
    EndItem;
  Result:='{"whole":'+BoolText(FWhole)+','+FSettings;
  if FLayers<>'' then
    Result:=Result+'"layers":['+FLayers+'],';
  if FStyles<>'' then
    Result:=Result+'"styles":{'+FStyles+'},';
  if FRemoved<>'' then
    Result:=Result+'"remove":['+FRemoved+'],';
  if FLinks<>'' then
    Result:=Result+'"links":['+FLinks+'],';
  Result:=Result+'"items":['+Copy(FItems,1,FUsed)+']}';
end;

{ Events }

function OhsCanvasEventText(const aEvent: TOhsCanvasEvent): string;
var
  lKeys: string;
  k: TOhsCanvasKey;
begin
  lKeys:='';
  for k:=Low(TOhsCanvasKey) to High(TOhsCanvasKey) do
    if k in aEvent.Keys then
      lKeys:=Trim(lKeys+' '+cKeys[k]);
  Result:=cActions[aEvent.Action]+#9+aEvent.Item+#9+aEvent.Grip+#9+OhsDrawNumber(aEvent.X)+#9+OhsDrawNumber(aEvent.Y)
    +#9+aEvent.Button+#9+lKeys+#9+aEvent.Value;
end;

function OhsParseCanvasEvent(const aText: string): TOhsCanvasEvent;
var
  lFields: TStringList;
  a: TOhsCanvasAction;
  k: TOhsCanvasKey;
begin
  Result.Action:=ocaNone;
  Result.Item:='';
  Result.Grip:='';
  Result.X:=0;
  Result.Y:=0;
  Result.Button:='';
  Result.Keys:=[];
  Result.Value:='';
  lFields:=Fields(aText);
  try
    if lFields.Count<8 then
      Exit;
    if not NumberOf(lFields[3],Result.X) or not NumberOf(lFields[4],Result.Y) then
      Exit;
    for a:=ocaDown to High(TOhsCanvasAction) do
      if lFields[0]=cActions[a] then
        Result.Action:=a;
    Result.Item:=lFields[1];
    Result.Grip:=lFields[2];
    Result.Button:=lFields[5];
    for k:=Low(TOhsCanvasKey) to High(TOhsCanvasKey) do
      if Pos(' '+cKeys[k]+' ',' '+lFields[6]+' ')>0 then
        Include(Result.Keys,k);
    Result.Value:=lFields[7];
  finally
    lFields.Free;
  end;
end;

{ Marks }

function OhsGuideMark(aVertical: Boolean; aAt: Double): string;
begin
  if aVertical then
    Result:='guide'#9'v'#9+OhsDrawNumber(aAt)+#10
  else
    Result:='guide'#9'h'#9+OhsDrawNumber(aAt)+#10;
end;

function OhsSnapMark(aX, aY: Double): string;
begin
  Result:='snap'#9+OhsDrawNumber(aX)+#9+OhsDrawNumber(aY)+#10;
end;

function OhsBandMark(aX1, aY1, aX2, aY2: Double): string;
begin
  Result:='band'#9+OhsDrawNumber(aX1)+#9+OhsDrawNumber(aY1)+#9+OhsDrawNumber(aX2)+#9+OhsDrawNumber(aY2)+#10;
end;

function OhsTextMark(aX, aY: Double; const aText: string): string;
begin
  Result:='text'#9+OhsDrawNumber(aX)+#9+OhsDrawNumber(aY)+#9+StringReplace(aText,#10,' ',[rfReplaceAll])+#10;
end;

function ParseMark(const aLine: string; out aMark: TOhsMark): Boolean;
var
  f: TStringList;
begin
  Result:=False;
  aMark.Kind:=omkText;
  aMark.X:=0;
  aMark.Y:=0;
  aMark.X2:=0;
  aMark.Y2:=0;
  aMark.Text:='';
  f:=Fields(aLine);
  try
    if (f[0]='guide') and (f.Count=3) then
    begin
      if f[1]='v' then
      begin
        aMark.Kind:=omkGuideV;
        Result:=NumberOf(f[2],aMark.X);
      end
      else if f[1]='h' then
      begin
        aMark.Kind:=omkGuideH;
        Result:=NumberOf(f[2],aMark.Y);
      end;
    end
    else if (f[0]='snap') and (f.Count=3) then
    begin
      aMark.Kind:=omkSnap;
      Result:=NumberOf(f[1],aMark.X) and NumberOf(f[2],aMark.Y);
    end
    else if (f[0]='band') and (f.Count=5) then
    begin
      aMark.Kind:=omkBand;
      Result:=NumberOf(f[1],aMark.X) and NumberOf(f[2],aMark.Y) and NumberOf(f[3],aMark.X2) and NumberOf(f[4],aMark.Y2);
    end
    else if (f[0]='text') and (f.Count>=4) then
    begin
      aMark.Text:=f[3];
      Result:=NumberOf(f[1],aMark.X) and NumberOf(f[2],aMark.Y);
    end;
  finally
    f.Free;
  end;
end;

function OhsParseMarks(const aText: string): TOhsMarks;
var
  lLines: TStringList;
  lMark: TOhsMark;
  i, n: Integer;
begin
  Result:=nil;
  n:=0;
  lLines:=LinesOf(aText);
  try
    SetLength(Result,lLines.Count);
    for i:=0 to lLines.Count-1 do
      if ParseMark(lLines[i],lMark) then
      begin
        Result[n]:=lMark;
        Inc(n);
      end;
  finally
    lLines.Free;
  end;
  SetLength(Result,n);
end;

{ Menus }

function OhsMenuItem(const aId, aCaption: string; aEnabled, aChecked: Boolean): string;
begin
  Result:=aId+#9+aCaption;
  if aChecked and not aEnabled then
    Result:=Result+#9'checked disabled'
  else if aChecked then
    Result:=Result+#9'checked'
  else if not aEnabled then
    Result:=Result+#9'disabled';
  Result:=Result+#10;
end;

function OhsMenuDivider: string;
begin
  Result:='-'#10;
end;

function OhsParseMenu(const aText: string): TOhsMenuLines;
var
  lLines, f: TStringList;
  i, n: Integer;
begin
  Result:=nil;
  n:=0;
  lLines:=LinesOf(aText);
  try
    SetLength(Result,lLines.Count);
    for i:=0 to lLines.Count-1 do
    begin
      Result[n].Id:='';
      Result[n].Caption:='';
      Result[n].Enabled:=True;
      Result[n].Checked:=False;
      if lLines[i]<>'-' then
      begin
        f:=Fields(lLines[i]);
        try
          if f.Count<2 then
            Continue;
          Result[n].Id:=f[0];
          Result[n].Caption:=f[1];
          if f.Count>2 then
          begin
            Result[n].Checked:=Pos('checked',f[2])>0;
            Result[n].Enabled:=Pos('disabled',f[2])=0;
          end;
        finally
          f.Free;
        end;
      end;
      Inc(n);
    end;
  finally
    lLines.Free;
  end;
  SetLength(Result,n);
end;

end.
