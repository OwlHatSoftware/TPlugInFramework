{ ohsPluginFramework - Fresnel adapters for toolbars and menus, and what all
  Fresnel adapters share.

    Bar := TDiv.Create(Self);
    Bar.Parent := Body;
    Toolbar := TOhsToolBarAdapter.Create('main', Bar);
    Registry.RegisterAdapter(Toolbar);               // location 'toolbar:main'

    Menus := TOhsMenuAdapter.Create('grid.context', GridPopup.Items);
    Registry.RegisterAdapter(Menus);                 // location 'menu:grid.context'

  Free the adapters after the plugins are unloaded and before the registry, or let
  the host form own nothing of theirs: an adapter notices when its container is
  freed and stops showing anything. }
unit ohs.plugin.fresnel.common;

{$mode Delphi}{$H+}
{$INTERFACES COM}

interface

uses
  Classes, SysUtils, FPImage, FPReadPNG,
  Fresnel.Classes, Fresnel.DOM, Fresnel.Controls, Fresnel.Images, Fresnel.Menus, FCL.Events,
  ohs.plugin.api, ohs.plugin.helpers, ohs.plugin.registry;

const
  cOhsCheckedClass = 'ohs-checked';
  cOhsToolBarClass = 'ohs-toolbar';
  cOhsPluginClass  = 'ohs-plugin';

  { Default look of what the adapters build. Add it to the form's stylesheet, or
    write your own rules for these classes. }
  cOhsPluginCSS =
    '.ohs-toolbar { display: flex; flex-direction: row; align-items: center; gap: 2px; padding: 2px 4px; }'+LineEnding+
    '.ohs-toolbar > button { padding: 3px 6px; }'+LineEnding+
    '.ohs-toolbar .ohs-separator { width: 1px; align-self: stretch; margin: 2px 4px; background-color: #c8c8c8; }'+LineEnding+
    '.ohs-checked { background-color: #cce4f7; border-color: #3a8ee6; }'+LineEnding+
    '.ohs-panel { display: flex; flex-direction: column; gap: 4px; padding: 6px; }'+LineEnding+
    '.ohs-panel-row { display: flex; flex-direction: row; align-items: center; gap: 4px; }'+LineEnding+
    '.ohs-panel-group { display: flex; flex-direction: column; gap: 4px; padding: 4px; }'+LineEnding+
    '.ohs-panel-row > .ohs-panel-group { flex-grow: 1; flex-basis: 0; align-self: stretch; }'+LineEnding+
    '.ohs-panel-group > .ohs-panel-row > .ohs-label { min-width: 90px; }'+LineEnding+
    '.ohs-panel-group > .ohs-list { flex-grow: 1; }'+LineEnding+
    // A group's caption stands above its box: after a label it covered the label's text (XERTools planner,
    // Monte Carlo's page without a licence, B6 of the test report of UT-20).
    '.ohs-label + .ohs-panel-group { margin-top: 8px; }'+LineEnding+
    '.ohs-list { min-height: 100px; }'+LineEnding+
    '.ohs-edit { min-width: 120px; }'+LineEnding+
    '.ohs-combo { min-width: 120px; }'+LineEnding+
    '.ohs-panel-row .ohs-edit { flex-grow: 1; }'+LineEnding+
    '.ohs-memo { min-height: 80px; font-family: Consolas, "DejaVu Sans Mono", monospace; }'+LineEnding+
    '.ohs-window .ohs-memo { flex-grow: 1; }'+LineEnding+
    // A list in a window takes the room that is left, as a memo or a table does.
    '.ohs-window .ohs-list { flex-grow: 1; }'+LineEnding+
    // The table does not scroll itself: its titles stay in place and only the box of its rows scrolls.
    '.ohs-table { display: flex; flex-direction: column; overflow: hidden; min-height: 80px; flex-grow: 1; border: 1px solid #c8c8c8; }'+LineEnding+
    '.ohs-table-headbox { display: flex; flex-direction: column; flex-shrink: 0; }'+LineEnding+
    '.ohs-table-body { display: flex; flex-direction: column; flex-grow: 1; flex-shrink: 1; flex-basis: 0; min-height: 0; overflow-x: hidden; overflow-y: scroll; }'+LineEnding+
    '.ohs-table-row { display: flex; flex-direction: row; align-items: center; height: 22px; flex-shrink: 0; }'+LineEnding+
    '.ohs-table-head { font-weight: bold; }'+LineEnding+
    '.ohs-table-cell { flex-grow: 1; flex-shrink: 1; flex-basis: 0; min-width: 60px; padding: 0 6px; white-space: nowrap; overflow: hidden; }'+LineEnding+
    '.ohs-table-right { text-align: right; }'+LineEnding+
    '.ohs-table-picked { background-color: #cce4f7; }'+LineEnding+
    // The periods share the width: a few get room, many get narrow, and none is wider than 64px.
    '.ohs-drawing { flex-grow: 1; flex-shrink: 1; min-height: 160px; min-width: 200px; background-color: #ffffff; border: 1px solid #c8c8c8; }'+LineEnding+
    '.ohs-chart { display: flex; flex-direction: row; align-items: flex-end; justify-content: space-around; gap: 2px; height: 150px; min-height: 150px; flex-shrink: 0; overflow: hidden; padding: 0 4px; border-bottom: 1px solid #c8c8c8; }'+LineEnding+
    '.ohs-chart-period { display: flex; flex-direction: row; align-items: flex-end; gap: 1px; height: 100%; flex-grow: 1; flex-shrink: 1; flex-basis: 0; min-width: 2px; max-width: 64px; }'+LineEnding+
    '.ohs-chart-bar { flex-grow: 3; flex-shrink: 1; flex-basis: 0; min-width: 1px; max-width: 36px; background-color: #2f6db5; }'+LineEnding+
    '.ohs-chart-bar2 { flex-grow: 2; flex-shrink: 1; flex-basis: 0; min-width: 1px; max-width: 24px; background-color: #9fc0e6; }'+LineEnding+
    '.ohs-progress { display: flex; flex-direction: column; gap: 2px; flex-shrink: 0; }'+LineEnding+
    '.ohs-progress-bar { height: 16px; }'+LineEnding+
    '.ohs-window { display: flex; flex-direction: column; gap: 6px; padding: 12px; height: 100%; box-sizing: border-box; overflow: auto; }'+LineEnding+
    // In a window the labels, rows and buttons keep their height: only a drawing, table, list or memo gives way.
    // Before, a long table pushed the rows around it down to nothing, and they were drawn over each other.
    '.ohs-window > * { flex-shrink: 0; }'+LineEnding+
    // A table and a drawing share the room that is left, the drawing the larger part; the table scrolls.
    '.ohs-window > .ohs-table { flex-basis: 0; flex-grow: 2; flex-shrink: 1; }'+LineEnding+
    '.ohs-window > .ohs-drawing { flex-grow: 3; flex-shrink: 1; min-height: 200px; }'+LineEnding+
    '.ohs-window > .ohs-list { flex-shrink: 1; }'+LineEnding+
    // A canvas, a tree and a list of properties take the room there is, also side by side in a row of a window.
    '.ohs-canvas { display: flex; flex-direction: column; flex-grow: 1; flex-shrink: 1; min-height: 160px; min-width: 200px; overflow: hidden; border: 1px solid #c8c8c8; }'+LineEnding+
    '.ohs-window > .ohs-canvas, .ohs-tab > .ohs-canvas { flex-grow: 5; flex-shrink: 1; flex-basis: 0; }'+LineEnding+
    '.ohs-tree { flex-grow: 1; flex-shrink: 1; min-height: 100px; min-width: 120px; overflow: auto; border: 1px solid #c8c8c8; }'+LineEnding+
    '.ohs-properties { display: flex; flex-direction: column; flex-grow: 1; flex-shrink: 1; min-height: 100px; min-width: 220px; overflow-x: hidden; overflow-y: auto; border: 1px solid #c8c8c8; padding: 4px; gap: 2px; }'+LineEnding+
    '.ohs-window > .ohs-tree, .ohs-window > .ohs-properties { flex-shrink: 1; flex-basis: 0; }'+LineEnding+
    '.ohs-property-group { font-weight: bold; flex-shrink: 0; padding: 4px 0 2px 0; }'+LineEnding+
    '.ohs-property-row { display: flex; flex-direction: row; align-items: center; gap: 4px; flex-shrink: 0; min-height: 24px; }'+LineEnding+
    '.ohs-property-caption { width: 40%; flex-shrink: 0; overflow: hidden; white-space: nowrap; }'+LineEnding+
    '.ohs-property-field { flex-grow: 1; flex-shrink: 1; flex-basis: 0; min-width: 60px; }'+LineEnding+
    '.ohs-property-wrong { border-color: #c0392b; }'+LineEnding+
    '.ohs-colour { display: flex; flex-direction: row; align-items: center; gap: 4px; }'+LineEnding+
    '.ohs-colour-swatch { width: 20px; height: 16px; flex-shrink: 0; border: 1px solid #8a8a8a; }'+LineEnding+
    // Beside a canvas: the room they need, and the canvas what is left
    '.ohs-tall-row > .ohs-canvas { flex-grow: 1000; flex-shrink: 1; flex-basis: 0; }'+LineEnding+
    '.ohs-tall-row > .ohs-tree { flex-grow: 1; flex-shrink: 1; flex-basis: auto; width: 200px; }'+LineEnding+
    '.ohs-tall-row > .ohs-properties { flex-grow: 1; flex-shrink: 0; flex-basis: auto; width: 240px; }'+LineEnding+
    // A row of a window with a canvas, a tree or a list of properties in it gives them the height there is.
    '.ohs-window > .ohs-tall-row, .ohs-tab > .ohs-tall-row { flex-grow: 5; flex-shrink: 1; flex-basis: 0; min-height: 160px; align-items: stretch; }'+LineEnding+
    '.ohs-window > .ohs-memo { flex-shrink: 1; }'+LineEnding+
    '.ohs-tab { display: flex; flex-direction: column; gap: 6px; padding: 8px; overflow: auto; }'+LineEnding+
    '.ohs-panel-row > .ohs-panel-group:only-child { flex-grow: 0; flex-basis: auto; align-self: flex-start; }'+LineEnding+
    '.ohs-tab > * { flex-shrink: 0; }'+LineEnding+
    // A split (OHS_CTRL_SPLIT) takes the room there is, as a canvas does; each part a column of its controls.
    '.ohs-split { width: auto; height: auto; min-height: 160px; min-width: 200px; flex-grow: 5; flex-shrink: 1; flex-basis: 0; }'+LineEnding+
    '.ohs-window > .ohs-split, .ohs-tab > .ohs-split { flex-grow: 5; flex-shrink: 1; flex-basis: 0; }'+LineEnding+
    '.ohs-split-part { display: flex; flex-direction: column; gap: 4px; min-width: 0; min-height: 0; overflow: hidden; }'+LineEnding+
    '.ohs-split-part > .ohs-canvas, .ohs-split-part > .ohs-properties, .ohs-split-part > .ohs-tree { flex-grow: 1; flex-shrink: 1; flex-basis: 0; width: auto; min-width: 0; }'+LineEnding+
    '.ohs-split-hidden { display: none; }'+LineEnding+
    // A ribbon of a panel spans the window, above the rest.
    '.ohs-window > .ohs-panel-ribbon { flex-shrink: 0; margin: -12px -12px 0 -12px; }'+LineEnding+
    '.ohs-panel-row.ohs-panel-ribbon { flex-wrap: wrap; align-items: flex-start; }';

type
  { Fresnel's file dialogs for plugins: assign FileDialog to TOhsUIRegistry.OnFileDialog. }
  TOhsFresnelFileDialogs = class
  public
    function FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
  end;

  { Base for the Fresnel adapters: knows when components it relies on are freed. }
  TOhsFresnelAdapter = class(TOhsUIAdapter)
  private
    FWatcher: TComponent;
  protected
    procedure Watch(aComponent: TComponent);
    procedure Unwatch(aComponent: TComponent);
    // aComponent is being freed; drop every reference to it
    procedure ComponentFreed(aComponent: TComponent); virtual;
  public
    constructor Create;
    destructor Destroy; override;
  end;

  { Ties a Fresnel control or menu item to the contribution it shows. Owned by the
    control, so it goes when the control goes and the contribution then forgets the
    control. }
  TOhsBinding = class(TComponent)
  private
    FItem: TOhsContribution;
    FAdapter: TOhsUIAdapter;
  public
    constructor Create(aControl: TComponent; aAdapter: TOhsUIAdapter; aItem: TOhsContribution); reintroduce;
    destructor Destroy; override;
    procedure Detach;
    procedure HandleEvent(aEvent: TAbstractEvent);
    procedure HandleNotify(Sender: TObject);
    property Item: TOhsContribution read FItem;
    property Adapter: TOhsUIAdapter read FAdapter;
  end;

  { Buttons in a container, usually a TDiv; 'toolbar:<id>'. }
  TOhsToolBarAdapter = class(TOhsFresnelAdapter)
  private
    FId: string;
    FContainer: TFresnelElement;
    FShowCaptions: Boolean;
    procedure Reorder(aFrom: TOhsContribution);
  protected
    procedure ComponentFreed(aComponent: TComponent); override;
    procedure Apply(aItem: TOhsContribution); virtual;
  public
    // Adds cOhsToolBarClass to aContainer
    constructor Create(const aId: string; aContainer: TFresnelElement);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    procedure Remove(aItem: TOhsContribution); override;
    procedure Update(aItem: TOhsContribution); override;
    property Id: string read FId;
    property Container: TFresnelElement read FContainer;
    // False shows glyph only buttons when a command has a glyph; captions also go
    // when the command asks for OHS_SIZE_SMALL
    property ShowCaptions: Boolean read FShowCaptions write FShowCaptions;
  end;

  { Items under a menu item: the Items of a TMainMenu or TPopupMenu, or a submenu;
    'menu:<id>'. With a caption the plugin items go in a submenu of that name. }
  TOhsMenuAdapter = class(TOhsFresnelAdapter)
  private
    FId: string;
    FParentItem: TMenuItem;
    FBase: Integer;
  protected
    procedure ComponentFreed(aComponent: TComponent); override;
    procedure Apply(aItem: TOhsContribution); virtual;
  public
    // Plugin items go after the items aParent has now
    constructor Create(const aId: string; aParent: TMenuItem);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    procedure Remove(aItem: TOhsContribution); override;
    procedure Update(aItem: TOhsContribution); override;
    property Id: string read FId;
    property ParentItem: TMenuItem read FParentItem;
  end;

{ A command's PNG glyph as image data, or nil. The caller frees it. }
function OhsGlyphImage(const aInfo: TOhsCommandInfo): TImageData;
{ Copies the glyph into a button's image; clears it when there is none. }
procedure OhsApplyGlyph(aButton: TTextButton; const aInfo: TOhsCommandInfo);
procedure OhsSetHidden(aElement: TFresnelElement; aHidden: Boolean);
procedure OhsSetClass(aElement: TFresnelElement; const aClass: string; aOn: Boolean);
{ Frees an element now, or after the command that is running returns when the
  element may be the one that started it. }
procedure OhsFreeElement(aElement: TComponent);
{ Around a call into a plugin from a control's event: elements freed meanwhile
  are freed after it, once the event has been handled (the next safe point of
  the application), since the element may be the control whose event is still
  being dispatched. }
procedure OhsEnterCall;
procedure OhsLeaveCall;

implementation

uses
  Fresnel.Dialogs, Fresnel.Forms;

type
  TOhsWatcher = class(TComponent)
  private
    FAdapter: TOhsFresnelAdapter;
  protected
    procedure Notification(aComponent: TComponent; aOperation: TOperation); override;
  end;

  { Frees the elements held back during a call, at the application's next safe
    point; and lets go of one that something else frees first (a plugin window's
    form frees its content itself). }
  TOhsPendingFreer = class(TComponent)
  private
    FQueued: Boolean;
  protected
    procedure Notification(aComponent: TComponent; aOperation: TOperation); override;
  public
    procedure Queue;
    procedure Run(aData: Pointer);
  end;

var
  GExecuting: Integer = 0;
  GPendingFree: TList = nil;
  GFreer: TOhsPendingFreer = nil;

procedure OhsFreeElement(aElement: TComponent);
begin
  if aElement=nil then
    Exit;
  if GExecuting>0 then
  begin
    if aElement is TFresnelElement then
      OhsSetHidden(TFresnelElement(aElement),True);
    if GPendingFree=nil then
      GPendingFree:=TList.Create;
    if GFreer=nil then
      GFreer:=TOhsPendingFreer.Create(nil);
    if GPendingFree.IndexOf(aElement)<0 then
    begin
      GPendingFree.Add(aElement);
      aElement.FreeNotification(GFreer);
    end;
  end
  else
    aElement.Free;
end;

procedure FreePending;
var
  lItem: TComponent;
begin
  if GPendingFree=nil then
    Exit;
  while GPendingFree.Count>0 do
  begin
    lItem:=TComponent(GPendingFree[GPendingFree.Count-1]);
    GPendingFree.Delete(GPendingFree.Count-1);
    if GFreer<>nil then
      lItem.RemoveFreeNotification(GFreer);
    lItem.Free;
  end;
end;

{ TOhsPendingFreer }

procedure TOhsPendingFreer.Notification(aComponent: TComponent; aOperation: TOperation);
begin
  inherited Notification(aComponent,aOperation);
  // Freed by its owner meanwhile: not again.
  if (aOperation=opRemove) and (GPendingFree<>nil) then
    GPendingFree.Remove(aComponent);
end;

// Without an application (a run without its loop) at once, as before.
procedure TOhsPendingFreer.Queue;
begin
  if FQueued then
    Exit;
  if Application=nil then
  begin
    FreePending;
    Exit;
  end;
  FQueued:=True;
  Application.QueueAsyncCall(Run,nil);
end;

procedure TOhsPendingFreer.Run(aData: Pointer);
begin
  FQueued:=False;
  // Another call under way: its end queues it again.
  if GExecuting=0 then
    FreePending;
end;

function OhsGlyphImage(const aInfo: TOhsCommandInfo): TImageData;
var
  lStream: TMemoryStream;
  lReader: TFPReaderPNG;
begin
  Result:=nil;
  if (aInfo.GlyphFormat<>OHS_GLYPH_PNG) or (Length(aInfo.Glyph)=0) then
    Exit;
  lStream:=TMemoryStream.Create;
  lReader:=TFPReaderPNG.Create;
  try
    lStream.WriteBuffer(aInfo.Glyph[0],Length(aInfo.Glyph));
    lStream.Position:=0;
    Result:=TImageData.Create(nil);
    try
      Result.LoadFromStream(lStream,lReader);
    except
      FreeAndNil(Result);
    end;
  finally
    lReader.Free;
    lStream.Free;
  end;
end;

procedure OhsApplyGlyph(aButton: TTextButton; const aInfo: TOhsCommandInfo);
var
  lImage: TImageData;
begin
  lImage:=OhsGlyphImage(aInfo);
  try
    if lImage<>nil then
      aButton.Image:=lImage;
  finally
    lImage.Free;
  end;
end;

procedure OhsSetHidden(aElement: TFresnelElement; aHidden: Boolean);
begin
  if aElement=nil then
    Exit;
  if aHidden then
    aElement.Style:='display: none'
  else if aElement.Style='display: none' then
    aElement.Style:='';
end;

procedure OhsSetClass(aElement: TFresnelElement; const aClass: string; aOn: Boolean);
begin
  if aElement=nil then
    Exit;
  if aOn then
  begin
    if not aElement.HasCSSClass(aClass) then
      aElement.AddCSSClass(aClass);
  end
  else if aElement.HasCSSClass(aClass) then
    aElement.RemoveCSSClass(aClass);
end;

{ TOhsWatcher }

procedure TOhsWatcher.Notification(aComponent: TComponent; aOperation: TOperation);
begin
  inherited Notification(aComponent,aOperation);
  if (aOperation=opRemove) and (FAdapter<>nil) then
    FAdapter.ComponentFreed(aComponent);
end;

{ TOhsFresnelFileDialogs }

function TOhsFresnelFileDialogs.FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
var
  lDialog: TCustomFileDialog;
begin
  Result:='';
  if aSave then
    lDialog:=TSaveDialog.Create(nil)
  else
    lDialog:=TOpenDialog.Create(nil);
  try
    lDialog.Title:=aTitle;
    lDialog.Filter:=aFilter;
    lDialog.FileName:=aFileName;
    if lDialog.Execute then
      Result:=lDialog.FileName;
  finally
    lDialog.Free;
  end;
end;

{ TOhsFresnelAdapter }

constructor TOhsFresnelAdapter.Create;
begin
  inherited Create;
  FWatcher:=TOhsWatcher.Create(nil);
  TOhsWatcher(FWatcher).FAdapter:=Self;
end;

destructor TOhsFresnelAdapter.Destroy;
begin
  // unregisters, which removes the controls, while the watcher still listens
  inherited Destroy;
  TOhsWatcher(FWatcher).FAdapter:=nil;
  // freeing it also drops every free notification it had
  FreeAndNil(FWatcher);
end;

procedure TOhsFresnelAdapter.Watch(aComponent: TComponent);
begin
  if (aComponent<>nil) and (FWatcher<>nil) then
    aComponent.FreeNotification(FWatcher);
end;

procedure TOhsFresnelAdapter.Unwatch(aComponent: TComponent);
begin
  if (aComponent<>nil) and (FWatcher<>nil) then
    aComponent.RemoveFreeNotification(FWatcher);
end;

procedure TOhsFresnelAdapter.ComponentFreed(aComponent: TComponent);
begin
end;

{ TOhsBinding }

constructor TOhsBinding.Create(aControl: TComponent; aAdapter: TOhsUIAdapter; aItem: TOhsContribution);
begin
  inherited Create(aControl);
  FAdapter:=aAdapter;
  FItem:=aItem;
end;

destructor TOhsBinding.Destroy;
begin
  if (FItem<>nil) and (FItem.Data=Self) then
  begin
    FItem.Element:=nil;
    FItem.Data:=nil;
  end;
  FItem:=nil;
  inherited Destroy;
end;

procedure TOhsBinding.Detach;
begin
  FItem:=nil;
  FAdapter:=nil;
end;

procedure TOhsBinding.HandleEvent(aEvent: TAbstractEvent);
begin
  HandleNotify(Self);
end;

procedure TOhsBinding.HandleNotify(Sender: TObject);
begin
  if (FItem=nil) or (FAdapter=nil) then
    Exit;
  OhsEnterCall;
  try
    FAdapter.Execute(FItem);
  finally
    OhsLeaveCall;
  end;
end;

procedure OhsEnterCall;
begin
  Inc(GExecuting);
end;

{ Not FreePending now: the call runs inside a control's event, and that control
  may be one of the elements (a window's Close button that closes the window),
  whose event is still being dispatched when the call returns. }
procedure OhsLeaveCall;
begin
  Dec(GExecuting);
  if (GExecuting=0) and (GPendingFree<>nil) and (GPendingFree.Count>0) and (GFreer<>nil) then
    GFreer.Queue;
end;

{ TOhsToolBarAdapter }

constructor TOhsToolBarAdapter.Create(const aId: string; aContainer: TFresnelElement);
begin
  inherited Create;
  FId:=aId;
  FContainer:=aContainer;
  FShowCaptions:=True;
  OhsSetClass(FContainer,cOhsToolBarClass,True);
  Watch(FContainer);
end;

destructor TOhsToolBarAdapter.Destroy;
begin
  inherited Destroy;
  Unwatch(FContainer);
end;

procedure TOhsToolBarAdapter.ComponentFreed(aComponent: TComponent);
begin
  if aComponent=FContainer then
    FContainer:=nil;
end;

function TOhsToolBarAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=(FContainer<>nil) and (aLocation.Kind='toolbar') and SameText(aLocation.Target,FId);
end;

procedure TOhsToolBarAdapter.Reorder(aFrom: TOhsContribution);
var
  lList: TList;
  i, lStart: Integer;
  lElement: TFresnelElement;
begin
  // Fresnel appends children; move the ones that sort after aFrom behind it
  lList:=TList.Create;
  try
    Registry.ItemsAt(aFrom.Location.Text,lList);
    lStart:=lList.IndexOf(aFrom);
    for i:=lStart+1 to lList.Count-1 do
    begin
      lElement:=TFresnelElement(TOhsContribution(lList[i]).Element);
      if lElement<>nil then
      begin
        lElement.Parent:=nil;
        lElement.Parent:=FContainer;
      end;
    end;
  finally
    lList.Free;
  end;
end;

procedure TOhsToolBarAdapter.Add(aItem: TOhsContribution);
var
  lInfo: TOhsCommandInfo;
  lElement: TFresnelElement;
  lButton: TButton;
  lBinding: TOhsBinding;
begin
  if FContainer=nil then
    Exit;
  lInfo:=aItem.ReadCommand;
  if lInfo.Kind=OHS_CMD_SEPARATOR then
  begin
    lElement:=TDiv.Create(FContainer.Owner);
    lElement.AddCSSClass('ohs-separator');
  end
  else
  begin
    lButton:=TButton.Create(FContainer.Owner);
    lButton.AddCSSClass(cOhsPluginClass);
    lElement:=lButton;
  end;
  lBinding:=TOhsBinding.Create(lElement,Self,aItem);
  if lElement is TButton then
    TButton(lElement).OnClick:=lBinding.HandleEvent;
  aItem.Element:=lElement;
  aItem.Data:=lBinding;
  lElement.Parent:=FContainer;
  Apply(aItem);
  Reorder(aItem);
end;

procedure TOhsToolBarAdapter.Apply(aItem: TOhsContribution);
var
  lInfo: TOhsCommandInfo;
  lButton: TButton;
  lHasGlyph: Boolean;
begin
  if aItem.Element=nil then
    Exit;
  lInfo:=aItem.ReadCommand;
  OhsSetHidden(TFresnelElement(aItem.Element),not lInfo.Visible);
  if not (aItem.Element is TButton) then
    Exit;
  lButton:=TButton(aItem.Element);
  lHasGlyph:=lInfo.GlyphFormat<>OHS_GLYPH_NONE;
  OhsApplyGlyph(lButton,lInfo);
  if lHasGlyph and ((not FShowCaptions) or (aItem.Size=OHS_SIZE_SMALL)) then
    lButton.Caption:=''
  else
    lButton.Caption:=lInfo.Caption;
  if lInfo.Hint<>'' then
    lButton.Hint:=lInfo.Hint
  else
    lButton.Hint:=lInfo.Caption;
  lButton.Enabled:=lInfo.Enabled;
  OhsSetClass(lButton,cOhsCheckedClass,lInfo.Checked);
end;

procedure TOhsToolBarAdapter.Remove(aItem: TOhsContribution);
var
  lElement: TComponent;
begin
  if aItem.Data is TOhsBinding then
    TOhsBinding(aItem.Data).Detach;
  lElement:=TComponent(aItem.Element);
  aItem.Element:=nil;
  aItem.Data:=nil;
  OhsFreeElement(lElement);
end;

procedure TOhsToolBarAdapter.Update(aItem: TOhsContribution);
begin
  Apply(aItem);
end;

{ TOhsMenuAdapter }

constructor TOhsMenuAdapter.Create(const aId: string; aParent: TMenuItem);
begin
  inherited Create;
  FId:=aId;
  FParentItem:=aParent;
  if FParentItem<>nil then
    FBase:=FParentItem.Count;
  Watch(FParentItem);
end;

destructor TOhsMenuAdapter.Destroy;
begin
  inherited Destroy;
  Unwatch(FParentItem);
end;

procedure TOhsMenuAdapter.ComponentFreed(aComponent: TComponent);
begin
  if aComponent=FParentItem then
    FParentItem:=nil;
end;

function TOhsMenuAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=(FParentItem<>nil) and (aLocation.Kind='menu') and SameText(aLocation.Target,FId);
end;

procedure TOhsMenuAdapter.Add(aItem: TOhsContribution);
var
  lMenuItem: TMenuItem;
  lBinding: TOhsBinding;
  lIndex: Integer;
begin
  if FParentItem=nil then
    Exit;
  lMenuItem:=TMenuItem.Create(FParentItem.Owner);
  lBinding:=TOhsBinding.Create(lMenuItem,Self,aItem);
  lMenuItem.OnClick:=lBinding.HandleNotify;
  aItem.Element:=lMenuItem;
  aItem.Data:=lBinding;
  lIndex:=FBase+Registry.IndexAt(aItem);
  if lIndex>FParentItem.Count then
    lIndex:=FParentItem.Count;
  FParentItem.Insert(lIndex,lMenuItem);
  Apply(aItem);
end;

procedure TOhsMenuAdapter.Apply(aItem: TOhsContribution);
var
  lInfo: TOhsCommandInfo;
  lMenuItem: TMenuItem;
begin
  if not (aItem.Element is TMenuItem) then
    Exit;
  lMenuItem:=TMenuItem(aItem.Element);
  lInfo:=aItem.ReadCommand;
  if lInfo.Kind=OHS_CMD_SEPARATOR then
    lMenuItem.Caption:='-'
  else
    lMenuItem.Caption:=lInfo.Caption;
  lMenuItem.Detail:=lInfo.Hint;
  lMenuItem.Enabled:=lInfo.Enabled;
  lMenuItem.Visible:=lInfo.Visible;
  lMenuItem.Checked:=(lInfo.Kind=OHS_CMD_TOGGLE) and lInfo.Checked;
end;

procedure TOhsMenuAdapter.Remove(aItem: TOhsContribution);
var
  lMenuItem: TMenuItem;
begin
  if aItem.Data is TOhsBinding then
    TOhsBinding(aItem.Data).Detach;
  lMenuItem:=TMenuItem(aItem.Element);
  aItem.Element:=nil;
  aItem.Data:=nil;
  if lMenuItem=nil then
    Exit;
  if lMenuItem.Parent<>nil then
    lMenuItem.Parent.Remove(lMenuItem);
  OhsFreeElement(lMenuItem);
end;

procedure TOhsMenuAdapter.Update(aItem: TOhsContribution);
begin
  Apply(aItem);
end;

finalization
  FreePending;
  if (GFreer<>nil) and (Application<>nil) then
    Application.RemoveAsyncCalls(GFreer);
  FreeAndNil(GFreer);
  FreeAndNil(GPendingFree);
end.
