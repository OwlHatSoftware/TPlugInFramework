{ ohsPluginFramework - the canvas and the colour field of plugin panels (level 4), as a host supplies them.

  The framework draws no scenes itself: a host with a CAD canvas derives one from TOhsCanvasView and
  registers it, and OHS_CTRL_CANVAS is there:

    OhsCanvasClass:=TMyCanvas;

  Without one AddControl gives a plugin nil. A colour (OHS_CTRL_COLOUR) has a plain field of its own here;
  a host with a colour picker registers its own in OhsColourClass. }
unit ohs.plugin.fresnel.canvas;

{$mode Delphi}{$H+}

interface

uses
  Classes, SysUtils, Fresnel.DOM, Fresnel.Classes, Fresnel.Controls, Fresnel.Edit;

type
  TOhsCanvasViewEvent = procedure(Sender: TObject; aEvent: Integer) of object;

  { A canvas: what IOhsCanvas asks of it, as strings. It calls Fire for each OHS_EVT_* of a canvas, with what
    happened in EventText (ohs.plugin.scene writes it). }
  TOhsCanvasView = class(TDiv)
  private
    FOnEvent: TOhsCanvasViewEvent;
  protected
    procedure Fire(aEvent: Integer);
  public
    // '' when shown, otherwise what is wrong
    function SetScene(const aScene: string): string; virtual; abstract;
    // Ids apart by #10
    procedure SelectItems(const aIds: string); virtual; abstract;
    function SelectedItems: string; virtual; abstract;
    procedure ScrollToItem(const aId: string); virtual; abstract;
    procedure Zoom(aWhat: Integer); virtual; abstract;
    procedure GetView(out aLeft, aBottom, aWidth, aHeight: Double); virtual; abstract;
    procedure SetView(aLeft, aBottom, aWidth, aHeight: Double); virtual; abstract;
    procedure SetPointer(const aName: string); virtual; abstract;
    procedure SetOverlay(const aOverlay: string); virtual; abstract;
    procedure ShowMenu(const aItems: string); virtual; abstract;
    function EventText: string; virtual; abstract;
    property OnEvent: TOhsCanvasViewEvent read FOnEvent write FOnEvent;
  end;
  TOhsCanvasViewClass = class of TOhsCanvasView;

  { A colour field: an edit with #RRGGBB, and a swatch of it. A host's own overrides the four methods. }
  TOhsColourView = class(TDiv)
  private
    FSwatch: TDiv;
    FEdit: TEdit;
    FOnChange: TNotifyEvent;
    procedure EditChanged(Sender: TObject);
    procedure ShowSwatch;
  protected
    procedure BuildField; virtual;
    function GetColour: string; virtual;
    procedure SetColour(const aValue: string); virtual;
    procedure SetFieldEnabled(aValue: Boolean); virtual;
    // The user chose another colour
    procedure Changed;
  public
    constructor Create(aOwner: TComponent); override;
    // #RRGGBB, or '' for none and for text that is no colour
    property Colour: string read GetColour write SetColour;
    property FieldEnabled: Boolean write SetFieldEnabled;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;
  TOhsColourViewClass = class of TOhsColourView;

const
  cOhsColourClass = 'ohs-colour';
  cOhsColourSwatchClass = 'ohs-colour-swatch';

var
  // nil: the host has no canvas
  OhsCanvasClass: TOhsCanvasViewClass = nil;
  OhsColourClass: TOhsColourViewClass = TOhsColourView;

// True for #RRGGBB
function OhsIsColour(const aText: string): Boolean;

implementation

function OhsIsColour(const aText: string): Boolean;
var
  i: Integer;
begin
  Result:=(Length(aText)=7) and (aText[1]='#');
  if Result then
    for i:=2 to 7 do
      if not (aText[i] in ['0'..'9','a'..'f','A'..'F']) then
        Exit(False);
end;

{ TOhsCanvasView }

procedure TOhsCanvasView.Fire(aEvent: Integer);
begin
  if Assigned(FOnEvent) then
    FOnEvent(Self,aEvent);
end;

{ TOhsColourView }

constructor TOhsColourView.Create(aOwner: TComponent);
begin
  inherited Create(aOwner);
  AddCSSClass(cOhsColourClass);
  BuildField;
end;

procedure TOhsColourView.BuildField;
begin
  FSwatch:=TDiv.Create(Self);
  FSwatch.AddCSSClass(cOhsColourSwatchClass);
  FSwatch.Parent:=Self;
  FEdit:=TEdit.Create(Self);
  FEdit.PlaceHolder:='#RRGGBB';
  FEdit.OnChange:=EditChanged;
  FEdit.Parent:=Self;
end;

procedure TOhsColourView.ShowSwatch;
begin
  if Colour='' then
    FSwatch.Style:='background-color: transparent'
  else
    FSwatch.Style:='background-color: '+Colour;
end;

// Told when the text is a colour, or empty: not at each letter on the way to one.
procedure TOhsColourView.EditChanged(Sender: TObject);
begin
  ShowSwatch;
  if (Trim(FEdit.Value)='') or OhsIsColour(Trim(FEdit.Value)) then
    Changed;
end;

procedure TOhsColourView.Changed;
begin
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

function TOhsColourView.GetColour: string;
begin
  Result:=Trim(FEdit.Value);
  if not OhsIsColour(Result) then
    Result:='';
end;

procedure TOhsColourView.SetColour(const aValue: string);
begin
  FEdit.Value:=aValue;
  ShowSwatch;
end;

procedure TOhsColourView.SetFieldEnabled(aValue: Boolean);
begin
  FEdit.Enabled:=aValue;
end;

end.
