{ ohsPluginFramework - display lists drawn with Fresnel (level 3).

  TOhsDrawingPainter draws a display list (ohs.plugin.drawing) with any Fresnel renderer:
  the screen, or a host's pages for print and PDF. Colours named by role come from
  OhsDrawingRoleColor, which a host may point at its own theme; colours given as #RRGGBB
  are drawn as they are. TOhsDrawingView is the element of OHS_CTRL_DRAWING: it draws its
  display list scaled to fit and tells which primitive a click was on. }
unit ohs.plugin.fresnel.drawing;

{$mode Delphi}{$H+}

interface

uses
  Classes, SysUtils, Math, FPImage,
  Fresnel.Classes, Fresnel.DOM, Fresnel.Graphics, Fresnel.Controls, Fresnel.Events, FCL.Events,
  ohs.plugin.api, ohs.plugin.drawing;

type
  // The colour of aRole; False for a role it does not know, which is then drawn in the text colour.
  TOhsRoleColorFunc = function(const aRole: string; out aColor: TFPColor): Boolean;

  { Draws display lists. aScale: pixels (of the renderer) a millimetre. }
  TOhsDrawingPainter = class
  private
    FElement: TFresnelElement;
    FFamily: string;
    FFonts: array of record Size: Integer; Bold: Boolean; Font: IFresnelFont; end;
    function FontFor(aPixels: Double; aBold: Boolean): IFresnelFont;
    procedure ThickLine(const aRenderer: IFresnelRenderer; const aColor: TFPColor; x1, y1, x2, y2, aWidth: Double);
  public
    // aElement: an element on the viewport whose fonts it uses.
    constructor Create(aElement: TFresnelElement);
    // Draws aDrawing with its top left at aLeft, aTop.
    procedure Paint(const aRenderer: IFresnelRenderer; const aDrawing: TOhsDrawing; aLeft, aTop, aScale: Double);
  end;

  TOhsDrawingClickEvent = procedure(Sender: TObject; const aId: string) of object;

  { The drawing control: a display list scaled to fit its box, keeping its shape. }
  TOhsDrawingView = class(TDiv)
  private
    FDrawing: TOhsDrawing;
    FPainter: TOhsDrawingPainter;
    FLastId: string;
    FOnClickItem: TOhsDrawingClickEvent;
    FScale, FLeft, FTop: Double;
    procedure HandleMouseDown(aEvent: TAbstractEvent);
  protected
    procedure DoRender(aRenderer: IFresnelRenderer); override;
  public
    constructor Create(aOwner: TComponent); override;
    destructor Destroy; override;
    procedure SetDisplayList(const aText: string);
    // The id under the point x, y of the element's client box; '' for none.
    function IdAt(x, y: Double): string;
    property Drawing: TOhsDrawing read FDrawing;
    // The id of the primitive last clicked
    property LastId: string read FLastId write FLastId;
    property OnClickItem: TOhsDrawingClickEvent read FOnClickItem write FOnClickItem;
  end;

// The colour of aRole in the light theme, or of #RRGGBB.
function OhsDefaultRoleColor(const aRole: string; out aColor: TFPColor): Boolean;
// aRole's colour through OhsDrawingRoleColor, for #RRGGBB as it is, and the text colour otherwise.
function OhsRoleColor(const aRole: string): TFPColor;

var
  // The colours of roles; a host sets its own, such as for a dark theme.
  OhsDrawingRoleColor: TOhsRoleColorFunc = OhsDefaultRoleColor;

implementation

function Rgb(r, g, b: Byte): TFPColor;
begin
  Result.Red:=r*$101;
  Result.Green:=g*$101;
  Result.Blue:=b*$101;
  Result.Alpha:=$FFFF;
end;

function HexColor(const aText: string; out aColor: TFPColor): Boolean;
var
  v: Integer;
begin
  Result:=(Length(aText)=7) and (aText[1]='#') and TryStrToInt('$'+Copy(aText,2,6),v);
  if Result then
    aColor:=Rgb((v shr 16) and $FF,(v shr 8) and $FF,v and $FF);
end;

function OhsDefaultRoleColor(const aRole: string; out aColor: TFPColor): Boolean;
begin
  Result:=True;
  if HexColor(aRole,aColor) then
    Exit;
  if aRole=OHS_ROLE_TEXT then aColor:=Rgb($20,$24,$2A)
  else if aRole=OHS_ROLE_GRID then aColor:=Rgb($DD,$E1,$E6)
  else if aRole=OHS_ROLE_AXIS then aColor:=Rgb($6B,$72,$80)
  else if aRole=OHS_ROLE_BAR then aColor:=Rgb($2F,$6F,$B5)
  else if aRole=OHS_ROLE_BAR_LIGHT then aColor:=Rgb($A9,$C6,$E8)
  else if aRole=OHS_ROLE_LINE then aColor:=Rgb($1B,$1F,$24)
  else if aRole=OHS_ROLE_CRITICAL then aColor:=Rgb($C8,$3A,$32)
  else if aRole=OHS_ROLE_MARKER then aColor:=Rgb($E0,$8A,$1E)
  else if aRole=OHS_ROLE_BACK then aColor:=Rgb($FF,$FF,$FF)
  else
    Result:=False;
end;

function OhsRoleColor(const aRole: string): TFPColor;
begin
  if HexColor(aRole,Result) then
    Exit;
  if Assigned(OhsDrawingRoleColor) and OhsDrawingRoleColor(aRole,Result) then
    Exit;
  if not (Assigned(OhsDrawingRoleColor) and OhsDrawingRoleColor(OHS_ROLE_TEXT,Result)) then
    OhsDefaultRoleColor(OHS_ROLE_TEXT,Result);
end;

{ TOhsDrawingPainter }

constructor TOhsDrawingPainter.Create(aElement: TFresnelElement);
begin
  inherited Create;
  FElement:=aElement;
end;

function TOhsDrawingPainter.FontFor(aPixels: Double; aBold: Boolean): IFresnelFont;
var
  lDesc: TFresnelFontDesc;
  lSize, i: Integer;
begin
  Result:=nil;
  if (FElement=nil) or (FElement.Viewport=nil) then
    Exit;
  lSize:=Math.Max(1,Round(aPixels*4)); // a quarter of a pixel apart
  for i:=0 to High(FFonts) do
    if (FFonts[i].Size=lSize) and (FFonts[i].Bold=aBold) then
      Exit(FFonts[i].Font);
  lDesc:=FElement.Font.GetDesc;
  if FFamily<>'' then
    lDesc.Family:=FFamily;
  lDesc.Size:=lSize/4;
  if aBold then
    lDesc.Weight:=700
  else
    lDesc.Weight:=400;
  try
    Result:=FElement.Viewport.AllocateFont(lDesc);
  except
    Result:=nil;
  end;
  if Result=nil then
    Exit;
  i:=Length(FFonts);
  SetLength(FFonts,i+1);
  FFonts[i].Size:=lSize;
  FFonts[i].Bold:=aBold;
  FFonts[i].Font:=Result;
end;

procedure TOhsDrawingPainter.ThickLine(const aRenderer: IFresnelRenderer; const aColor: TFPColor;
  x1, y1, x2, y2, aWidth: Double);
var
  lPoints: array[0..3] of TFresnelPoint;
  dx, dy, lLength, nx, ny: Double;
begin
  if aWidth<=1.2 then
  begin
    aRenderer.Line(aColor,x1,y1,x2,y2);
    Exit;
  end;
  dx:=x2-x1;
  dy:=y2-y1;
  lLength:=Hypot(dx,dy);
  if lLength=0 then
    Exit;
  nx:=-dy/lLength*aWidth/2;
  ny:=dx/lLength*aWidth/2;
  lPoints[0].X:=x1+nx; lPoints[0].Y:=y1+ny;
  lPoints[1].X:=x2+nx; lPoints[1].Y:=y2+ny;
  lPoints[2].X:=x2-nx; lPoints[2].Y:=y2-ny;
  lPoints[3].X:=x1-nx; lPoints[3].Y:=y1-ny;
  aRenderer.Polygon(aColor,@lPoints[0],4);
end;

procedure TOhsDrawingPainter.Paint(const aRenderer: IFresnelRenderer; const aDrawing: TOhsDrawing;
  aLeft, aTop, aScale: Double);
const
  cPointMM = 25.4/72;
var
  i, j: Integer;
  lFont: IFresnelFont;
  lSize: TFresnelPoint;
  // Not x, y, w and h: inside the with below those would be the item's own X, Y, W and H (Pascal does not tell
  // case apart), so each paint moved the item to where it was drawn, and the next one, after a scroll, drew the
  // rectangles and texts far off (XERTools planner 1.8.0, Monte Carlo's chart).
  lX, lY, lW, lH: Double;
begin
  for i:=0 to High(aDrawing.Items) do
    with aDrawing.Items[i] do
      case Kind of
        odkRect:
          begin
            lX:=aLeft+Math.Min(X,X+W)*aScale;
            lY:=aTop+Math.Min(Y,Y+H)*aScale;
            lW:=Abs(W)*aScale;
            lH:=Abs(H)*aScale;
            if Fill<>'' then
              aRenderer.FillRect(OhsRoleColor(Fill),RectFre(lX,lY,lX+lW,lY+lH));
            if Color<>'' then
            begin
              aRenderer.Line(OhsRoleColor(Color),lX,lY,lX+lW,lY);
              aRenderer.Line(OhsRoleColor(Color),lX+lW,lY,lX+lW,lY+lH);
              aRenderer.Line(OhsRoleColor(Color),lX+lW,lY+lH,lX,lY+lH);
              aRenderer.Line(OhsRoleColor(Color),lX,lY+lH,lX,lY);
            end;
          end;
        odkLine:
          ThickLine(aRenderer,OhsRoleColor(Color),aLeft+X*aScale,aTop+Y*aScale,aLeft+X2*aScale,
            aTop+Y2*aScale,Width*aScale);
        odkPoly:
          begin
            j:=0;
            while j+3<=High(Points) do
            begin
              ThickLine(aRenderer,OhsRoleColor(Color),aLeft+Points[j]*aScale,aTop+Points[j+1]*aScale,
                aLeft+Points[j+2]*aScale,aTop+Points[j+3]*aScale,Width*aScale);
              Inc(j,2);
            end;
          end;
        odkText:
          begin
            lFont:=FontFor(Size*cPointMM*aScale,Bold);
            if (lFont=nil) or (Text='') then
              Continue;
            lSize:=lFont.TextSize(Text);
            lX:=aLeft+X*aScale;
            case Align of
              odaCenter: lX:=lX-lSize.X/2;
              odaRight: lX:=lX-lSize.X;
            end;
            aRenderer.TextOut(lX,aTop+Y*aScale,lFont,OhsRoleColor(Color),Text);
          end;
      end;
end;

{ TOhsDrawingView }

constructor TOhsDrawingView.Create(aOwner: TComponent);
begin
  inherited Create(aOwner);
  FPainter:=TOhsDrawingPainter.Create(Self);
  AddEventListener(evtMouseDown,HandleMouseDown);
end;

destructor TOhsDrawingView.Destroy;
begin
  FreeAndNil(FPainter);
  inherited Destroy;
end;

procedure TOhsDrawingView.SetDisplayList(const aText: string);
begin
  FDrawing:=OhsParseDrawing(aText);
  Invalidate;
end;

procedure TOhsDrawingView.DoRender(aRenderer: IFresnelRenderer);
var
  lBox: TFresnelRect;
  w, h: Double;
begin
  inherited DoRender(aRenderer);
  lBox:=UsedClientBox;
  w:=lBox.Right-lBox.Left;
  h:=lBox.Bottom-lBox.Top;
  FScale:=0;
  if (FDrawing.Width<=0) or (FDrawing.Height<=0) or (w<=0) or (h<=0) then
    Exit;
  FScale:=Math.Min(w/FDrawing.Width,h/FDrawing.Height);
  FLeft:=(w-FDrawing.Width*FScale)/2;
  FTop:=(h-FDrawing.Height*FScale)/2;
  FPainter.Paint(aRenderer,FDrawing,lBox.Left+FLeft,lBox.Top+FTop,FScale);
end;

function TOhsDrawingView.IdAt(x, y: Double): string;
var
  lBox: TFresnelRect;
  w, h, lScale: Double;
begin
  Result:='';
  lBox:=UsedClientBox;
  w:=lBox.Right-lBox.Left;
  h:=lBox.Bottom-lBox.Top;
  if (FDrawing.Width<=0) or (FDrawing.Height<=0) or (w<=0) or (h<=0) then
    Exit;
  lScale:=Math.Min(w/FDrawing.Width,h/FDrawing.Height);
  Result:=OhsDrawingHit(FDrawing,(x-(w-FDrawing.Width*lScale)/2)/lScale,(y-(h-FDrawing.Height*lScale)/2)/lScale,
    3/lScale);
end;

procedure TOhsDrawingView.HandleMouseDown(aEvent: TAbstractEvent);
var
  p: TFresnelPoint;
  lEvent: TFresnelMouseEvent;
begin
  if not (aEvent is TFresnelMouseEvent) then
    Exit;
  lEvent:=TFresnelMouseEvent(aEvent);
  if Viewport<>nil then
    p:=Viewport.ViewportToClientPos(Self,lEvent.ViewportX,lEvent.ViewportY)
  else
    p:=PointFre(lEvent.X,lEvent.Y);
  FLastId:=IdAt(p.X,p.Y);
  if Assigned(FOnClickItem) then
    FOnClickItem(Self,FLastId);
end;

end.
