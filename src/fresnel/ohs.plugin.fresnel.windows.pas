{ ohsPluginFramework - plugin panels in windows of their own.

    Windows := TOhsWindowAdapter.Create(MainForm);
    Windows.Stylesheet := MyCSS + cOhsPluginCSS;    // the look of the host's dialogs
    Registry.RegisterAdapter(Windows);               // location 'window:600x400'

  A plugin asks for a panel at 'window:[<width>x<height>]' (560x420 when left out),
  with the window's title as the panel's caption, and adds controls as to any panel.
  The window is a Fresnel dialog form over the host's window. The plugin closes it by
  removing the panel (IOhsUI.Remove with the handle AddPanel gave). When the user
  closes it, the plugin hears OHS_EVT_CLOSE (without a control) and the panel goes.

  The host's window waits until a window closes. With ',free' behind the size
  ('window:1100x700,free') both can be used, such as a drawing beside a table.

  The icon at the top left of a window is the host's: OnIcon hears of each window as it
  opens, with no glyph, and again when the plugin gives its panel one (IOhsControlLook.
  SetGlyph, a PNG). The framework does not draw it, as only the host knows the system's
  window. }
unit ohs.plugin.fresnel.windows;

{$mode Delphi}{$H+}
{$INTERFACES COM}

interface

uses
  Classes, SysUtils, Fresnel.Classes, Fresnel.DOM, Fresnel.Controls, Fresnel.Forms,
  Fresnel.Dialogs.DialogForm,
  ohs.plugin.api, ohs.plugin.helpers, ohs.plugin.registry, ohs.plugin.fresnel.common,
  ohs.plugin.fresnel.panels;

const
  cOhsWindowClass = 'ohs-window';
  cOhsWindowWidth = 560;
  cOhsWindowHeight = 420;

type
  // Where a window of aWidth by aHeight goes; the adapter centres it on the parent without one.
  TOhsWindowBoundsEvent = function(aParent: TFresnelViewport; aWidth, aHeight: Integer): TFresnelRect of object;
  // The icon of window aForm: the PNG its plugin gave, empty for the host's own.
  TOhsWindowIconEvent = procedure(aForm: TFresnelDialogForm; const aPng: TBytes) of object;

  { The windows of plugin panels; 'window:[<width>x<height>][,free]'. }
  TOhsWindowAdapter = class(TOhsFresnelAdapter)
  private
    FParent: TFresnelViewport;
    FStylesheet: string;
    FOnBounds: TOhsWindowBoundsEvent;
    FOnIcon: TOhsWindowIconEvent;
    FWindows: TList;
    function Find(aForm: TObject): Integer;
    function Opener: TFresnelViewport;
    procedure PanelGlyph(aPanel: TObject; const aPng: TBytes);
    procedure FormCloseQuery(Sender: TObject; var aCanClose: Boolean);
    procedure FormClosed(Sender: TObject);
    procedure UserClosed(aIndex: Integer);
  protected
    procedure ComponentFreed(aComponent: TComponent); override;
  public
    constructor Create(aParent: TFresnelViewport);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    function CreatePanel(aItem: TOhsContribution): IOhsPanel; override;
    procedure Remove(aItem: TOhsContribution); override;
    // The number of plugin windows open
    function WindowCount: Integer;
    // The dialog form of window aIndex, for a host that tests or arranges them
    function WindowForm(aIndex: Integer): TFresnelDialogForm;
    property Stylesheet: string read FStylesheet write FStylesheet;
    property OnBounds: TOhsWindowBoundsEvent read FOnBounds write FOnBounds;
    // Each window as it opens (no glyph), and the glyph its plugin gives it
    property OnIcon: TOhsWindowIconEvent read FOnIcon write FOnIcon;
  end;

// The size in a location such as 'window:600x400'; the defaults for none.
procedure OhsWindowSize(const aLocation: TOhsLocation; out aWidth, aHeight: Integer);
// Whether the host's window can be used while this one is open: 'window:600x400,free'.
function OhsWindowFree(const aLocation: TOhsLocation): Boolean;

implementation

type
  { A window: its form, the panel in it and the contribution it shows. }
  TOhsWindow = class
    Form: TFresnelDialogForm;
    Content: TDiv;
    Panel: TOhsFresnelPanel;
    PanelRef: IOhsPanel;
    Item: TOhsContribution;
    Closing: Boolean;
  end;

procedure OhsWindowSize(const aLocation: TOhsLocation; out aWidth, aHeight: Integer);
var
  lText: string;
  x: Integer;
begin
  aWidth:=cOhsWindowWidth;
  aHeight:=cOhsWindowHeight;
  lText:=LowerCase(aLocation.Target);
  x:=Pos(',',lText);
  if x>0 then
    lText:=Copy(lText,1,x-1);
  x:=Pos('x',lText);
  if x=0 then
    Exit;
  aWidth:=StrToIntDef(Copy(lText,1,x-1),cOhsWindowWidth);
  aHeight:=StrToIntDef(Copy(lText,x+1,MaxInt),cOhsWindowHeight);
  if (aWidth<200) or (aWidth>4000) then
    aWidth:=cOhsWindowWidth;
  if (aHeight<120) or (aHeight>4000) then
    aHeight:=cOhsWindowHeight;
end;

function OhsWindowFree(const aLocation: TOhsLocation): Boolean;
begin
  Result:=Pos(',free,',LowerCase(StringReplace(aLocation.Target,' ','',[rfReplaceAll]))+',')>0;
end;

{ TOhsWindowAdapter }

constructor TOhsWindowAdapter.Create(aParent: TFresnelViewport);
begin
  inherited Create;
  FParent:=aParent;
  FWindows:=TList.Create;
  FStylesheet:=cOhsPluginCSS;
  if FParent<>nil then
    Watch(FParent);
end;

destructor TOhsWindowAdapter.Destroy;
begin
  // the registry takes every window away first, which closes them
  inherited Destroy;
  if FParent<>nil then
    Unwatch(FParent);
  FWindows.Free;
end;

procedure TOhsWindowAdapter.ComponentFreed(aComponent: TComponent);
begin
  if aComponent=FParent then
    FParent:=nil;
end;

function TOhsWindowAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=aLocation.Kind='window';
end;

procedure TOhsWindowAdapter.Add(aItem: TOhsContribution);
begin
  // commands and columns have no place in a window
end;

function TOhsWindowAdapter.Find(aForm: TObject): Integer;
begin
  for Result:=0 to FWindows.Count-1 do
    if TOhsWindow(FWindows[Result]).Form=aForm then
      Exit;
  Result:=-1;
end;

// What a window that is waited for goes above: the plugin's window it is opened from, or the host's.
function TOhsWindowAdapter.Opener: TFresnelViewport;
begin
  Result:=OhsEventViewport;
  if (Result=nil) or (Find(Result)<0) then
    Result:=FParent;
end;

function TOhsWindowAdapter.CreatePanel(aItem: TOhsContribution): IOhsPanel;
var
  lWindow: TOhsWindow;
  lWidth, lHeight: Integer;
  lBounds: TFresnelRect;
begin
  OhsWindowSize(aItem.Location,lWidth,lHeight);
  lWindow:=TOhsWindow.Create;
  lWindow.Item:=aItem;
  lWindow.Form:=TFresnelDialogForm.CreateNew(nil);
  lWindow.Form.Caption:=aItem.Caption;
  if Assigned(FOnBounds) then
    lBounds:=FOnBounds(FParent,lWidth,lHeight)
  else if FParent is TFresnelCustomForm then
  begin
    lBounds:=TFresnelCustomForm(FParent).FormBounds;
    lBounds:=BoundsRectFre(lBounds.Left+((lBounds.Right-lBounds.Left)-lWidth)/2,
      lBounds.Top+((lBounds.Bottom-lBounds.Top)-lHeight)/2,lWidth,lHeight);
  end
  else
    lBounds:=BoundsRectFre(100,100,lWidth,lHeight);
  lWindow.Form.FormBounds:=lBounds;
  lWindow.Form.Stylesheet.Text:=FStylesheet;
  lWindow.Form.OnCloseQuery:=FormCloseQuery;
  lWindow.Form.OnClose:=FormClosed;
  // The content and the controls in it belong to the form, so they go with it.
  lWindow.Content:=TDiv.Create(lWindow.Form);
  lWindow.Content.AddCSSClass(cOhsWindowClass);
  lWindow.Content.AddCSSClass(cOhsPluginClass);
  lWindow.Panel:=TOhsFresnelPanel.Create(lWindow.Content,nil,nil);
  lWindow.Panel.OnGlyph:=PanelGlyph;
  lWindow.PanelRef:=lWindow.Panel;
  FWindows.Add(lWindow);
  aItem.Element:=lWindow.Content;
  aItem.Data:=lWindow;
  if OhsWindowFree(aItem.Location) then
  begin
    lWindow.Form.Open(FParent,lWindow.Content);
    // It stays above the host's window, which no longer waits for it.
    lWindow.Form.UnregisterModal(lWindow.Form);
  end
  else
    // Above the window it is opened from: that one waits, and would hide it when it is clicked.
    lWindow.Form.Open(Opener,lWindow.Content);
  // The host's icon until the plugin gives one; the window exists now.
  if Assigned(FOnIcon) then
    FOnIcon(lWindow.Form,nil);
  Result:=lWindow.Panel;
end;

// The plugin gave the panel of a window a glyph: the host shows it as the window's icon.
procedure TOhsWindowAdapter.PanelGlyph(aPanel: TObject; const aPng: TBytes);
var
  i: Integer;
begin
  if not Assigned(FOnIcon) then
    Exit;
  for i:=0 to FWindows.Count-1 do
    if (TOhsWindow(FWindows[i]).Panel=aPanel) and (TOhsWindow(FWindows[i]).Form<>nil) then
    begin
      FOnIcon(TOhsWindow(FWindows[i]).Form,aPng);
      Exit;
    end;
end;

// The user closed window aIndex: the plugin hears of it, and its panel goes, which closes the window.
procedure TOhsWindowAdapter.UserClosed(aIndex: Integer);
var
  lWindow: TOhsWindow;
begin
  lWindow:=TOhsWindow(FWindows[aIndex]);
  if lWindow.Closing then
    Exit;
  lWindow.Closing:=True;
  lWindow.Panel.NotifyClosed;
  // The plugin may have removed it while it heard of it.
  if (FWindows.IndexOf(lWindow)>=0) and (Registry<>nil) then
    Registry.Remove(lWindow.Item.Handle);
end;

procedure TOhsWindowAdapter.FormCloseQuery(Sender: TObject; var aCanClose: Boolean);
var
  i: Integer;
begin
  aCanClose:=False;
  i:=Find(Sender);
  if i>=0 then
    UserClosed(i);
end;

procedure TOhsWindowAdapter.FormClosed(Sender: TObject);
var
  i: Integer;
begin
  i:=Find(Sender);
  if i>=0 then
    UserClosed(i);
end;

procedure TOhsWindowAdapter.Remove(aItem: TOhsContribution);
var
  lWindow: TOhsWindow;
  lForm: TFresnelDialogForm;
  i: Integer;
begin
  if not (aItem.Data is TOhsWindow) then
    Exit;
  lWindow:=TOhsWindow(aItem.Data);
  FWindows.Remove(lWindow);
  lForm:=lWindow.Form;
  lWindow.Form:=nil;
  lWindow.Panel.Kill;
  lWindow.PanelRef:=nil;
  if lForm<>nil then
  begin
    // A window opened from this one stays, above what this one was above.
    for i:=0 to FWindows.Count-1 do
      if (TOhsWindow(FWindows[i]).Form<>nil) and (TOhsWindow(FWindows[i]).Form.PopupParent=lForm) then
        TOhsWindow(FWindows[i]).Form.PopupParent:=lForm.PopupParent;
    lForm.OnCloseQuery:=nil;
    lForm.OnClose:=nil;
    // It frees itself, with the content, at the next safe point.
    lForm.Close;
  end;
  lWindow.Free;
  aItem.Element:=nil;
  aItem.Data:=nil;
end;

function TOhsWindowAdapter.WindowCount: Integer;
begin
  Result:=FWindows.Count;
end;

function TOhsWindowAdapter.WindowForm(aIndex: Integer): TFresnelDialogForm;
begin
  if (aIndex>=0) and (aIndex<FWindows.Count) then
    Result:=TOhsWindow(FWindows[aIndex]).Form
  else
    Result:=nil;
end;

end.
