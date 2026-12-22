{ ohsPluginFramework - plugin panels built from standard Fresnel controls.

    Side := TDiv.Create(Self);
    Side.Parent := Body;
    Panels := TOhsPanelAdapter.Create('side', Side);
    Registry.RegisterAdapter(Panels);                // location 'panel:side'

  A plugin asks for a panel and adds controls by kind; this unit makes a TLabel,
  TButton, TEdit, TMemo, TCheckBox, TComboBox, TGroupBox, a row TDiv, a TListBox or a
  table of TDiv rows for each. A ribbon (OHS_CTRL_RIBBON) is made by the kit in OhsPanelRibbon,
  which the unit ohs.plugin.fresnel.ribbon sets; without it a ribbon is a row of groups. A split
  (OHS_CTRL_SPLIT) is a Fresnel TSplitter.
  The plugin sees them only as IOhsControl, so it never touches a Fresnel object.
  When the host frees a control, its IOhsControl keeps working and does nothing. }
unit ohs.plugin.fresnel.panels;

{$mode Delphi}{$H+}
{$INTERFACES COM}

interface

uses
  Classes, SysUtils,
  Fresnel.Classes, Fresnel.DOM, Fresnel.Controls, Fresnel.Edit, Fresnel.Memo, Fresnel.Toggles,
  Fresnel.ComboBox, Fresnel.ListBox, Fresnel.ProgressBar, Fresnel.Events, FCL.Events, Fresnel.Splitter, Fresnel.Images,
  ohs.plugin.api, ohs.plugin.helpers, ohs.plugin.registry, ohs.plugin.fresnel.common,
  ohs.plugin.fresnel.drawing, ohs.plugin.fresnel.canvas, ohs.plugin.fresnel.properties;

const
  cOhsPanelClass = 'ohs-panel';
  cOhsPanelRowClass = 'ohs-panel-row';
  cOhsPanelGroupClass = 'ohs-panel-group';
  cOhsTableClass = 'ohs-table';
  cOhsTableRowClass = 'ohs-table-row';
  cOhsTableHeadClass = 'ohs-table-head';
  cOhsTableCellClass = 'ohs-table-cell';
  cOhsTableRightClass = 'ohs-table-right';
  cOhsTablePickedClass = 'ohs-table-picked';
  // A table's titles stay in place over its rows, which scroll in a box of their own.
  cOhsTableHeadBoxClass = 'ohs-table-headbox';
  cOhsTableBodyClass = 'ohs-table-body';
  cOhsListClass = 'ohs-list';
  cOhsEditClass = 'ohs-edit';
  cOhsMemoClass = 'ohs-memo';
  cOhsComboClass = 'ohs-combo';
  cOhsLabelClass = 'ohs-label';
  cOhsChartClass = 'ohs-chart';
  cOhsDrawingClass = 'ohs-drawing';
  cOhsCanvasElementClass = 'ohs-canvas';
  // A row with a canvas, a tree or a list of properties in it, which takes the height there is.
  cOhsTallRowClass = 'ohs-tall-row';
  cOhsProgressClass = 'ohs-progress';
  cOhsProgressBarClass = 'ohs-progress-bar';
  cOhsChartPeriodClass = 'ohs-chart-period';
  cOhsChartBarClass = 'ohs-chart-bar';
  cOhsChartBar2Class = 'ohs-chart-bar2';
  // The height of a bar with a share of 1, in pixels; the chart is a little higher
  cOhsChartBarHeight = 140;
  // A split, its two parts and the box in each that holds the controls
  cOhsSplitClass = 'ohs-split';
  cOhsSplitPartClass = 'ohs-split-part';
  cOhsSplitHiddenClass = 'ohs-split-hidden';
  // A ribbon of a panel
  cOhsPanelRibbonClass = 'ohs-panel-ribbon';
  // The width of the part at the right of a split, in pixels, until it is set or dragged
  cOhsSplitWidth = 300;

type
  { What the ribbon of a panel (OHS_CTRL_RIBBON) is made with. The unit ohs.plugin.fresnel.ribbon
    sets OhsPanelRibbon to its own; a host without it gets a row of groups. Buttons of the ribbon
    are TTextButton, whatever the kit makes them of. }
  TOhsPanelRibbonKit = class
  public
    function CreateRibbon(aOwner: TComponent): TFresnelElement; virtual; abstract;
    // The group with that caption on the tab with that caption; each is made when there is none
    function Group(aRibbon: TFresnelElement; const aTab, aGroup: string): TFresnelElement; virtual; abstract;
    // A button, or a toggle button, at the end of the group
    function AddButton(aGroup: TFresnelElement; const aCaption: string; aToggle: Boolean;
      aOnClick: TFresnelEventHandler): TTextButton; virtual; abstract;
    // Another element at the end of the group, such as a combo box
    procedure AddControl(aGroup, aControl: TFresnelElement); virtual; abstract;
    // Takes an item out of its group and frees it
    procedure RemoveItem(aGroup, aItem: TFresnelElement); virtual; abstract;
    function GetCaption(aButton: TTextButton): string; virtual; abstract;
    procedure SetCaption(aButton: TTextButton; const aCaption: string); virtual; abstract;
    function GetChecked(aButton: TTextButton): Boolean; virtual; abstract;
    procedure SetChecked(aButton: TTextButton; aValue: Boolean); virtual; abstract;
    procedure SetSize(aGroup: TFresnelElement; aButton: TTextButton; aSize: Integer); virtual; abstract; // OHS_SIZE_*
  end;

  // How a panel takes its controls
var
  // The kit of ribbons of panels; nil makes them rows of groups
  OhsPanelRibbon: TOhsPanelRibbonKit = nil;

type
  TOhsFresnelPanel = class;

  // The glyph a plugin gave the panel of a window (IOhsControlLook.SetGlyph): PNG bytes, empty for none.
  TOhsPanelGlyphEvent = procedure(aPanel: TObject; const aPng: TBytes) of object;

  TOhsPanelMode = (
    opmPlain,       // into its container
    opmRibbon,      // groups only, made by OhsPanelRibbon
    opmRibbonGroup, // buttons, toggles and other controls of a group of a ribbon
    opmSplit        // the first into the part at the left, the others into the one at the right
  );

  { IOhsControl over one Fresnel element. }
  TOhsFresnelControl = class(TInterfacedObject, IOhsControl, IOhsControlLook)
  private
    FTop: TOhsFresnelPanel;
    // A button of a ribbon, by OhsPanelRibbon; a toggle tells OHS_EVT_CHANGE
    FRibbonItem: Boolean;
    FRibbonGroup: TFresnelElement;
    // A split: the part at the right, its bar
    FSplitRight: TFresnelElement;
    FSplitBar: TFresnelElement;
    FElement: TFresnelElement;
    FKind: Integer;
    FId: string;
    FText: string;
    FSubPanel: IOhsPanel;
    // A table: its rows (the titles first), the texts of its cells, and the row picked
    FRows: TList;
    FCells: array of array of string;
    FPicked: Integer;
    // The box of the titles, which does not scroll, and the box of the rows, which does.
    FTableHead: TDiv;
    FTableBody: TDiv;
    // A progress control: the text over the bar, and the bar
    FProgressText: TLabel;
    FProgressBar: TProgressBar;
    procedure SetProgress(const aText: string);
    procedure Fire(aEvent: Integer);
    procedure FillTable(const aText: string);
    procedure FillChart(const aText: string);
    procedure ShowPicked;
    procedure RowClicked(aEvent: TAbstractEvent);
    procedure Clicked(aEvent: TAbstractEvent);
    procedure Toggled(aEvent: TAbstractEvent);
    procedure Changed(Sender: TObject);
    function SplitShown: Boolean;
    procedure ShowSplit(aShown: Boolean);
    procedure SetSplitWidth(const aText: string);
    procedure DrawingClicked(Sender: TObject; const aId: string);
    procedure CanvasEvent(Sender: TObject; aEvent: Integer);
  public
    function GetId: POhsChar; stdcall;
    function GetKind: Integer; stdcall;
    function GetText: POhsChar; stdcall;
    procedure SetText(aText: POhsChar); stdcall;
    function GetChecked: LongBool; stdcall;
    procedure SetChecked(aValue: LongBool); stdcall;
    function GetItemIndex: Integer; stdcall;
    procedure SetItemIndex(aValue: Integer); stdcall;
    procedure SetItems(aItems: POhsChar); stdcall;
    procedure SetEnabled(aValue: LongBool); stdcall;
    procedure SetVisible(aValue: LongBool); stdcall;
    procedure SetHint(aText: POhsChar); stdcall;
    function AsPanel: IOhsPanel; stdcall;
    // IOhsControlLook
    procedure SetGlyph(aData: Pointer; aSize, aFormat: Integer); stdcall;
    procedure SetSize(aSize: Integer); stdcall;
    property Element: TFresnelElement read FElement;
    destructor Destroy; override;
  end;

  { The control of a canvas, which is an IOhsCanvas as well. }
  TOhsFresnelCanvas = class(TOhsFresnelControl, IOhsCanvas)
  private
    FResult: string;
    FSelected: string;
    FEvent: string;
    function View: TOhsCanvasView;
  public
    function SetScene(aScene: POhsChar): POhsChar; stdcall;
    procedure Select(aIds: POhsChar); stdcall;
    function GetSelected: POhsChar; stdcall;
    procedure ScrollTo(aId: POhsChar); stdcall;
    procedure Zoom(aWhat: Integer); stdcall;
    procedure GetView(out aLeft, aBottom, aWidth, aHeight: Double); stdcall;
    procedure SetView(aLeft, aBottom, aWidth, aHeight: Double); stdcall;
    procedure SetCursor(aName: POhsChar); stdcall;
    procedure SetOverlay(aOverlay: POhsChar); stdcall;
    procedure ShowMenu(aItems: POhsChar); stdcall;
    function GetEvent: POhsChar; stdcall;
  end;

  { IOhsPanel over a container element. The panel a plugin gets is the top one;
    groups and rows are panels inside it that share its events. The top panel also has
    IOhsControlLook: SetGlyph gives the glyph to OnGlyph, such as the icon of a window. }
  TOhsFresnelPanel = class(TInterfacedObject, IOhsPanel, IOhsControlLook)
  private
    FTop: TOhsFresnelPanel;          // Self for the top panel; nil once dead
    FContainer: TFresnelElement;     // where controls go
    FCaptioned: TCustomCaptionedBox; // SetCaption changes this, when there is one
    FMode: TOhsPanelMode;
    FSplitRight: TFresnelElement;    // a split: where the controls after the first go
    FControls: TInterfaceList;       // of IOhsControl, this panel's own; keeps them alive
    FOwn: TList;                     // the same, as TOhsFresnelControl
    // only on the top panel:
    FEvents: IOhsControlEvents;
    FAll: TList;                     // every TOhsFresnelControl
    FPanels: TList;                  // every nested TOhsFresnelPanel
    FWatcher: TComponent;
    FOnGlyph: TOhsPanelGlyphEvent;
    procedure ElementFreed(aComponent: TComponent);
    function Owner: TComponent;
  public
    constructor Create(aContainer: TFresnelElement; aCaptioned: TCustomCaptionedBox; aTop: TOhsFresnelPanel);
    destructor Destroy; override;
    // Frees the controls and cuts the plugin off; for the top panel only
    procedure Kill;
    function AddControl(aKind: Integer; aId, aCaption: POhsChar): IOhsControl; stdcall;
    function FindControl(aId: POhsChar): IOhsControl; stdcall;
    procedure SetEvents(const aEvents: IOhsControlEvents); stdcall;
    procedure SetCaption(aCaption: POhsChar); stdcall;
    procedure Clear; stdcall;
    // Tells the plugin its window was closed: OHS_EVT_CLOSE with no control
    procedure NotifyClosed;
    // IOhsControlLook: the glyph goes to OnGlyph (PNG only); a panel has no size
    procedure SetGlyph(aData: Pointer; aSize, aFormat: Integer); stdcall;
    procedure SetSize(aSize: Integer); stdcall;
    property Container: TFresnelElement read FContainer;
    // Where the glyph of SetGlyph goes; set by the adapter, such as that of windows
    property OnGlyph: TOhsPanelGlyphEvent read FOnGlyph write FOnGlyph;
  end;

  { Panels inside a host container; 'panel:<id>'. Each panel is a TGroupBox with the
    caption the plugin gave, or a TDiv without one. }
  TOhsPanelAdapter = class(TOhsFresnelAdapter)
  private
    FId: string;
    FContainer: TFresnelElement;
  protected
    procedure ComponentFreed(aComponent: TComponent); override;
  public
    constructor Create(const aId: string; aContainer: TFresnelElement);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    function CreatePanel(aItem: TOhsContribution): IOhsPanel; override;
    procedure Remove(aItem: TOhsContribution); override;
    property Id: string read FId;
    property Container: TFresnelElement read FContainer;
  end;

// The window with the control whose event a plugin handles now; nil outside one. Only to compare: it may be gone.
function OhsEventViewport: TFresnelViewport;

implementation

var
  GEventViewport: TFresnelViewport = nil;

function OhsEventViewport: TFresnelViewport;
begin
  Result:=GEventViewport;
end;

type
  { The splitter of OHS_CTRL_SPLIT: the part at the right has the width that was set. }
  TOhsSplitter = class(TSplitter)
  public
    procedure SetRightWidth(aWidth: Integer);
  end;

procedure TOhsSplitter.SetRightWidth(aWidth: Integer);
begin
  Anchored:=1;
  SetAnchoredBasis(aWidth);
end;

type
  TOhsPanelWatcher = class(TComponent)
  private
    FPanel: TOhsFresnelPanel;
  protected
    procedure Notification(aComponent: TComponent; aOperation: TOperation); override;
  end;

procedure TOhsPanelWatcher.Notification(aComponent: TComponent; aOperation: TOperation);
begin
  inherited Notification(aComponent,aOperation);
  if (aOperation=opRemove) and (FPanel<>nil) then
    FPanel.ElementFreed(aComponent);
end;

{ TOhsFresnelControl }

procedure TOhsFresnelControl.Fire(aEvent: Integer);
var
  lEvents: IOhsControlEvents;
  lWas: TFresnelViewport;
begin
  if (FTop=nil) or (FElement=nil) then
    Exit;
  lEvents:=FTop.FEvents;
  if lEvents=nil then
    Exit;
  OhsEnterCall;
  lWas:=GEventViewport;
  GEventViewport:=FElement.Viewport;
  try
    try
      lEvents.ControlEvent(Self,aEvent);
    except
    end;
  finally
    GEventViewport:=lWas;
    OhsLeaveCall;
  end;
end;

procedure TOhsFresnelControl.Clicked(aEvent: TAbstractEvent);
begin
  Fire(OHS_EVT_CLICK);
end;

procedure TOhsFresnelControl.Toggled(aEvent: TAbstractEvent);
begin
  Fire(OHS_EVT_CHANGE);
end;

procedure TOhsFresnelControl.Changed(Sender: TObject);
begin
  Fire(OHS_EVT_CHANGE);
end;

procedure TOhsFresnelControl.DrawingClicked(Sender: TObject; const aId: string);
begin
  Fire(OHS_EVT_CLICK);
end;

procedure TOhsFresnelControl.CanvasEvent(Sender: TObject; aEvent: Integer);
begin
  Fire(aEvent);
end;

destructor TOhsFresnelControl.Destroy;
begin
  FRows.Free;
  inherited Destroy;
end;

{ The table again from aText: rows apart by #10, cells by #9, the titles first. The rows before are freed;
  a click on a row or one of its cells picks it. }
procedure TOhsFresnelControl.FillTable(const aText: string);
var
  lLines: TStringList;
  lCells: TStringList;
  lRow: TDiv;
  lCell: TDiv;
  lText: TLabel;
  lRight: array of Boolean;
  r, c: Integer;
  lTitle: string;
begin
  if FElement=nil then
    Exit;
  if FRows=nil then
    FRows:=TList.Create;
  for r:=FRows.Count-1 downto 0 do
    OhsFreeElement(TComponent(FRows[r]));
  FRows.Clear;
  FCells:=nil;
  FPicked:=-1;
  if FTableHead=nil then
  begin
    FTableHead:=TDiv.Create(FElement.Owner);
    FTableHead.AddCSSClass(cOhsTableHeadBoxClass);
    FTableHead.Parent:=FElement;
    FTableBody:=TDiv.Create(FElement.Owner);
    FTableBody.AddCSSClass(cOhsTableBodyClass);
    FTableBody.Parent:=FElement;
  end;
  // The rows always have a scrollbar; the titles leave as much room on the right, so the columns line up.
  if FElement.Viewport<>nil then
    FTableHead.Style:=Format('padding-right: %dpx;',[Round(FElement.Viewport.ScrollbarsWidth[False])]);
  lLines:=TStringList.Create;
  lCells:=TStringList.Create;
  try
    lLines.LineBreak:=#10;
    lLines.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
    lCells.Delimiter:=#9;
    lCells.StrictDelimiter:=True;
    lRight:=nil;
    SetLength(FCells,lLines.Count);
    for r:=0 to lLines.Count-1 do
    begin
      lCells.DelimitedText:=lLines[r];
      SetLength(FCells[r],lCells.Count);
      lRow:=TDiv.Create(FElement.Owner);
      lRow.AddCSSClass(cOhsTableRowClass);
      if r=0 then
        lRow.AddCSSClass(cOhsTableHeadClass)
      else
      begin
        lRow.Tag:=r-1;
        lRow.AddEventListener(evtClick,RowClicked);
      end;
      for c:=0 to lCells.Count-1 do
      begin
        lTitle:=lCells[c];
        if r=0 then
        begin
          if Length(lRight)<=c then
            SetLength(lRight,c+1);
          lRight[c]:=(lTitle<>'') and (lTitle[1]='>');
          if lRight[c] then
            Delete(lTitle,1,1);
        end;
        FCells[r][c]:=lTitle;
        // A block with the text in it: text-align places the text of a block, not of a label.
        lCell:=TDiv.Create(FElement.Owner);
        lCell.AddCSSClass(cOhsTableCellClass);
        if (c<Length(lRight)) and lRight[c] then
          lCell.AddCSSClass(cOhsTableRightClass);
        lText:=TLabel.Create(FElement.Owner);
        lText.Caption:=lTitle;
        if r>0 then
        begin
          // Both know the row: a click on the text comes to the cell.
          lCell.Tag:=r-1;
          lText.Tag:=r-1;
          lCell.AddEventListener(evtClick,RowClicked);
        end;
        lText.Parent:=lCell;
        lCell.Parent:=lRow;
      end;
      if r=0 then
        lRow.Parent:=FTableHead
      else
        lRow.Parent:=FTableBody;
      FRows.Add(lRow);
    end;
  finally
    lCells.Free;
    lLines.Free;
  end;
end;

{ The chart again from aText: a period a line, its bars' shares apart by #9. The periods before are freed. }
procedure TOhsFresnelControl.FillChart(const aText: string);
var
  lLines: TStringList;
  lShares: TStringList;
  lPeriod: TDiv;
  lBar: TDiv;
  lShare: Double;
  r, c: Integer;
  lFormat: TFormatSettings;
begin
  if FElement=nil then
    Exit;
  if FRows=nil then
    FRows:=TList.Create;
  for r:=FRows.Count-1 downto 0 do
    OhsFreeElement(TComponent(FRows[r]));
  FRows.Clear;
  lFormat:=DefaultFormatSettings;
  lFormat.DecimalSeparator:='.';
  lLines:=TStringList.Create;
  lShares:=TStringList.Create;
  try
    lLines.LineBreak:=#10;
    lLines.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
    lShares.Delimiter:=#9;
    lShares.StrictDelimiter:=True;
    for r:=0 to lLines.Count-1 do
    begin
      lShares.DelimitedText:=lLines[r];
      lPeriod:=TDiv.Create(FElement.Owner);
      lPeriod.AddCSSClass(cOhsChartPeriodClass);
      for c:=0 to lShares.Count-1 do
      begin
        lShare:=StrToFloatDef(Trim(lShares[c]),0,lFormat);
        if lShare<0 then
          lShare:=0
        else if lShare>1 then
          lShare:=1;
        lBar:=TDiv.Create(FElement.Owner);
        if c=0 then
          lBar.AddCSSClass(cOhsChartBarClass)
        else
          lBar.AddCSSClass(cOhsChartBar2Class);
        lBar.Style:=Format('height:%dpx',[Round(lShare*cOhsChartBarHeight)]);
        lBar.Parent:=lPeriod;
      end;
      lPeriod.Parent:=FElement;
      FRows.Add(lPeriod);
    end;
  finally
    lShares.Free;
    lLines.Free;
  end;
end;

procedure TOhsFresnelControl.ShowPicked;
var
  r: Integer;
begin
  if FRows=nil then
    Exit;
  for r:=1 to FRows.Count-1 do
    if r-1=FPicked then
      TDiv(FRows[r]).AddCSSClass(cOhsTablePickedClass)
    else
      TDiv(FRows[r]).RemoveCSSClass(cOhsTablePickedClass);
end;

procedure TOhsFresnelControl.RowClicked(aEvent: TAbstractEvent);
begin
  if not (aEvent.Sender is TComponent) or (FPicked=TComponent(aEvent.Sender).Tag) then
    Exit;
  FPicked:=TComponent(aEvent.Sender).Tag;
  ShowPicked;
  Fire(OHS_EVT_CHANGE);
end;

function TOhsFresnelControl.GetId: POhsChar; stdcall;
begin
  Result:=POhsChar(FId);
end;

function TOhsFresnelControl.GetKind: Integer; stdcall;
begin
  Result:=FKind;
end;

// Numbers to and from plugins have a point for decimals.
function PointFormat: TFormatSettings;
begin
  Result:=DefaultFormatSettings;
  Result.DecimalSeparator:='.';
end;

function TOhsFresnelControl.GetText: POhsChar; stdcall;
var
  lCombo: TComboBox;
  i: Integer;
begin
  FText:='';
  try
    if FProgressBar<>nil then
      FText:=FormatFloat('0.####',FProgressBar.Position,PointFormat)
    else if FElement is TOhsDrawingView then
      FText:=TOhsDrawingView(FElement).LastId
    else if FElement is TOhsCanvasView then
      FText:=TOhsCanvasView(FElement).EventText
    else if FElement is TOhsColourView then
      FText:=TOhsColourView(FElement).Colour
    else if FElement is TOhsTreeView then
      FText:=TOhsTreeView(FElement).PickedId
    else if FElement is TOhsPropertyView then
      FText:=TOhsPropertyView(FElement).LastChange
    else if FElement is TLabel then
      FText:=TLabel(FElement).Caption
    else if FRibbonItem and (FElement is TTextButton) and (OhsPanelRibbon<>nil) then
      FText:=OhsPanelRibbon.GetCaption(TTextButton(FElement))
    else if FElement is TTextButton then
      FText:=TTextButton(FElement).Caption
    else if FElement is TEdit then
      FText:=TEdit(FElement).Value
    else if FElement is TMemo then
      FText:=TMemo(FElement).Text
    else if FElement is TCheckBox then
      FText:=TCheckBox(FElement).Caption
    else if FElement is TComboBox then
    begin
      lCombo:=TComboBox(FElement);
      if (lCombo.ItemIndex>=0) and (lCombo.ItemIndex<lCombo.Items.Count) then
        FText:=lCombo.Items[lCombo.ItemIndex];
    end
    else if FElement is TListBox then
    begin
      if (TListBox(FElement).ItemIndex>=0) and (TListBox(FElement).ItemIndex<TListBox(FElement).Items.Count) then
        FText:=TListBox(FElement).Items[TListBox(FElement).ItemIndex];
    end
    else if (FKind=OHS_CTRL_TABLE) and (FElement<>nil) then
    begin
      // The cells of the row picked, apart by #9.
      if (FPicked>=0) and (FPicked+1<=High(FCells)) then
        for i:=0 to High(FCells[FPicked+1]) do
        begin
          if i>0 then
            FText:=FText+#9;
          FText:=FText+FCells[FPicked+1][i];
        end;
    end
    else if FElement is TCustomCaptionedBox then
      FText:=TCustomCaptionedBox(FElement).Caption;
  except
    FText:='';
  end;
  Result:=POhsChar(FText);
end;

procedure TOhsFresnelControl.SetProgress(const aText: string);
var
  lShare: Double;
  lTab: Integer;
begin
  lTab:=Pos(#9,aText);
  if lTab>0 then
  begin
    lShare:=StrToFloatDef(Trim(Copy(aText,1,lTab-1)),0,PointFormat);
    FProgressText.Caption:=Copy(aText,lTab+1,MaxInt);
  end
  else
    lShare:=StrToFloatDef(Trim(aText),0,PointFormat);
  if lShare<0 then
    lShare:=0
  else if lShare>1 then
    lShare:=1;
  FProgressBar.Position:=lShare;
end;

procedure TOhsFresnelControl.SetText(aText: POhsChar); stdcall;
var
  lText: string;
  lCombo: TComboBox;
begin
  lText:=OhsStr(aText);
  try
    if FProgressBar<>nil then
      SetProgress(lText)
    else if FElement is TOhsColourView then
      TOhsColourView(FElement).Colour:=lText
    else if FElement is TOhsTreeView then
      TOhsTreeView(FElement).PickedId:=lText
    else if FElement is TOhsPropertyView then
      TOhsPropertyView(FElement).SetValue(lText)
    else if FElement is TLabel then
      TLabel(FElement).Caption:=lText
    else if FSplitRight<>nil then
      SetSplitWidth(lText)
    else if FRibbonItem and (FElement is TTextButton) and (OhsPanelRibbon<>nil) then
      OhsPanelRibbon.SetCaption(TTextButton(FElement),lText)
    else if FElement is TTextButton then
      TTextButton(FElement).Caption:=lText
    else if FElement is TEdit then
      TEdit(FElement).Value:=lText
    else if FElement is TMemo then
      TMemo(FElement).Text:=lText
    else if FElement is TCheckBox then
      TCheckBox(FElement).Caption:=lText
    else if FElement is TComboBox then
    begin
      lCombo:=TComboBox(FElement);
      lCombo.ItemIndex:=lCombo.Items.IndexOf(lText);
    end
    else if FElement is TListBox then
      TListBox(FElement).ItemIndex:=TListBox(FElement).Items.IndexOf(lText)
    else if FElement is TCustomCaptionedBox then
      TCustomCaptionedBox(FElement).Caption:=lText;
  except
  end;
end;

function TOhsFresnelControl.GetChecked: LongBool; stdcall;
begin
  Result:=False;
  try
    if FElement is TCheckBox then
      Result:=TCheckBox(FElement).Checked
    else if FSplitRight<>nil then
      Result:=SplitShown
    else if FRibbonItem and (FElement is TTextButton) and (OhsPanelRibbon<>nil) then
      Result:=OhsPanelRibbon.GetChecked(TTextButton(FElement));
  except
  end;
end;

procedure TOhsFresnelControl.SetChecked(aValue: LongBool); stdcall;
begin
  try
    if FElement is TCheckBox then
      TCheckBox(FElement).Checked:=aValue
    else if FSplitRight<>nil then
      ShowSplit(aValue)
    else if FRibbonItem and (FElement is TTextButton) and (OhsPanelRibbon<>nil) then
      OhsPanelRibbon.SetChecked(TTextButton(FElement),aValue);
  except
  end;
end;

function TOhsFresnelControl.SplitShown: Boolean;
begin
  Result:=(FElement<>nil) and not FSplitRight.HasCSSClass(cOhsSplitHiddenClass);
end;

procedure TOhsFresnelControl.ShowSplit(aShown: Boolean);
begin
  if FElement=nil then
    Exit;
  // A class, not the style: the style of the part has its width.
  OhsSetClass(FSplitRight,cOhsSplitHiddenClass,not aShown);
  OhsSetClass(FSplitBar,cOhsSplitHiddenClass,not aShown);
end;

procedure TOhsFresnelControl.SetSplitWidth(const aText: string);
var
  lWidth: Integer;
begin
  lWidth:=StrToIntDef(Trim(aText),0);
  if (FElement=nil) or (lWidth<=0) then
    Exit;
  TOhsSplitter(FElement).SetRightWidth(lWidth);
end;

procedure TOhsFresnelControl.SetGlyph(aData: Pointer; aSize, aFormat: Integer); stdcall;
var
  lInfo: TOhsCommandInfo;
  lImage: TImageData;
begin
  if not (FElement is TTextButton) then
    Exit;
  try
    if (aData=nil) or (aSize<=0) then
    begin
      TTextButton(FElement).Image:=nil;
      Exit;
    end;
    lInfo:=Default(TOhsCommandInfo);
    lInfo.GlyphFormat:=aFormat;
    SetLength(lInfo.Glyph,aSize);
    Move(aData^,lInfo.Glyph[0],aSize);
    lImage:=OhsGlyphImage(lInfo);
    try
      if lImage<>nil then
        TTextButton(FElement).Image:=lImage;
    finally
      lImage.Free;
    end;
  except
  end;
end;

procedure TOhsFresnelControl.SetSize(aSize: Integer); stdcall;
begin
  try
    if FRibbonItem and (FElement is TTextButton) and (OhsPanelRibbon<>nil) then
      OhsPanelRibbon.SetSize(FRibbonGroup,TTextButton(FElement),aSize);
  except
  end;
end;

function TOhsFresnelControl.GetItemIndex: Integer; stdcall;
begin
  Result:=-1;
  try
    if FElement is TComboBox then
      Result:=TComboBox(FElement).ItemIndex
    else if FElement is TOhsTreeView then
      Result:=TOhsTreeView(FElement).Line
    else if FElement is TListBox then
      Result:=TListBox(FElement).ItemIndex
    else if (FKind=OHS_CTRL_TABLE) and (FElement<>nil) then
      Result:=FPicked;
  except
  end;
end;

procedure TOhsFresnelControl.SetItemIndex(aValue: Integer); stdcall;
begin
  try
    if FElement is TComboBox then
      TComboBox(FElement).ItemIndex:=aValue
    else if FElement is TOhsTreeView then
      TOhsTreeView(FElement).Line:=aValue
    else if FElement is TListBox then
      TListBox(FElement).ItemIndex:=aValue
    else if (FKind=OHS_CTRL_TABLE) and (FElement<>nil) then
    begin
      if (aValue<0) or (aValue>=High(FCells)) then
        aValue:=-1;
      FPicked:=aValue;
      ShowPicked;
    end;
  except
  end;
end;

procedure TOhsFresnelControl.SetItems(aItems: POhsChar); stdcall;
var
  lLines: TStringList;
begin
  try
    if FKind=OHS_CTRL_TABLE then
    begin
      FillTable(OhsStr(aItems));
      Exit;
    end;
    if FKind=OHS_CTRL_CHART then
    begin
      FillChart(OhsStr(aItems));
      Exit;
    end;
    if FElement is TOhsDrawingView then
    begin
      TOhsDrawingView(FElement).SetDisplayList(OhsStr(aItems));
      Exit;
    end;
    if FElement is TOhsCanvasView then
    begin
      TOhsCanvasView(FElement).SetScene(OhsStr(aItems));
      Exit;
    end;
    if FElement is TOhsTreeView then
    begin
      TOhsTreeView(FElement).SetLines(OhsStr(aItems));
      Exit;
    end;
    if FElement is TOhsPropertyView then
    begin
      TOhsPropertyView(FElement).SetProperties(OhsStr(aItems));
      Exit;
    end;
    lLines:=TStringList.Create;
    try
      lLines.LineBreak:=#10;
      lLines.Text:=StringReplace(OhsStr(aItems),#13,'',[rfReplaceAll]);
      if FElement is TComboBox then
        TComboBox(FElement).Items.Assign(lLines)
      else if FElement is TListBox then
        TListBox(FElement).Items.Assign(lLines)
      else if FElement is TMemo then
        TMemo(FElement).Lines.Assign(lLines);
    finally
      lLines.Free;
    end;
  except
  end;
end;

procedure TOhsFresnelControl.SetEnabled(aValue: LongBool); stdcall;
begin
  try
    if FElement is TCustomButton then
      TCustomButton(FElement).Enabled:=aValue
    else if FElement is TOhsColourView then
      TOhsColourView(FElement).FieldEnabled:=aValue
    else if FElement is TEdit then
      TEdit(FElement).Enabled:=aValue
    else if FElement is TMemo then
      TMemo(FElement).Enabled:=aValue
    else if FElement is TComboBox then
      TComboBox(FElement).Enabled:=aValue
    else if FElement is TListBox then
      TListBox(FElement).Enabled:=aValue;
  except
  end;
end;

procedure TOhsFresnelControl.SetVisible(aValue: LongBool); stdcall;
begin
  try
    OhsSetHidden(FElement,not aValue);
  except
  end;
end;

procedure TOhsFresnelControl.SetHint(aText: POhsChar); stdcall;
begin
  if FElement<>nil then
    FElement.Hint:=OhsStr(aText);
end;

function TOhsFresnelControl.AsPanel: IOhsPanel; stdcall;
begin
  Result:=FSubPanel;
end;

{ TOhsFresnelCanvas }

// nil once the element is gone
function TOhsFresnelCanvas.View: TOhsCanvasView;
begin
  if Element is TOhsCanvasView then
    Result:=TOhsCanvasView(Element)
  else
    Result:=nil;
end;

function TOhsFresnelCanvas.SetScene(aScene: POhsChar): POhsChar; stdcall;
begin
  FResult:='the canvas is gone';
  if View<>nil then
    try
      FResult:=View.SetScene(OhsStr(aScene));
    except
      on E: Exception do
        FResult:=E.Message;
    end;
  Result:=POhsChar(FResult);
end;

procedure TOhsFresnelCanvas.Select(aIds: POhsChar); stdcall;
begin
  if View<>nil then
    try
      View.SelectItems(OhsStr(aIds));
    except
    end;
end;

function TOhsFresnelCanvas.GetSelected: POhsChar; stdcall;
begin
  FSelected:='';
  if View<>nil then
    try
      FSelected:=View.SelectedItems;
    except
    end;
  Result:=POhsChar(FSelected);
end;

procedure TOhsFresnelCanvas.ScrollTo(aId: POhsChar); stdcall;
begin
  if View<>nil then
    try
      View.ScrollToItem(OhsStr(aId));
    except
    end;
end;

procedure TOhsFresnelCanvas.Zoom(aWhat: Integer); stdcall;
begin
  if View<>nil then
    try
      View.Zoom(aWhat);
    except
    end;
end;

procedure TOhsFresnelCanvas.GetView(out aLeft, aBottom, aWidth, aHeight: Double); stdcall;
begin
  aLeft:=0;
  aBottom:=0;
  aWidth:=0;
  aHeight:=0;
  if View<>nil then
    try
      View.GetView(aLeft,aBottom,aWidth,aHeight);
    except
    end;
end;

procedure TOhsFresnelCanvas.SetView(aLeft, aBottom, aWidth, aHeight: Double); stdcall;
begin
  if View<>nil then
    try
      View.SetView(aLeft,aBottom,aWidth,aHeight);
    except
    end;
end;

procedure TOhsFresnelCanvas.SetCursor(aName: POhsChar); stdcall;
begin
  if View<>nil then
    try
      View.SetPointer(OhsStr(aName));
    except
    end;
end;

procedure TOhsFresnelCanvas.SetOverlay(aOverlay: POhsChar); stdcall;
begin
  if View<>nil then
    try
      View.SetOverlay(OhsStr(aOverlay));
    except
    end;
end;

procedure TOhsFresnelCanvas.ShowMenu(aItems: POhsChar); stdcall;
begin
  if View<>nil then
    try
      View.ShowMenu(OhsStr(aItems));
    except
    end;
end;

function TOhsFresnelCanvas.GetEvent: POhsChar; stdcall;
begin
  FEvent:='';
  if View<>nil then
    try
      FEvent:=View.EventText;
    except
    end;
  Result:=POhsChar(FEvent);
end;

{ TOhsFresnelPanel }

constructor TOhsFresnelPanel.Create(aContainer: TFresnelElement; aCaptioned: TCustomCaptionedBox;
  aTop: TOhsFresnelPanel);
begin
  inherited Create;
  FContainer:=aContainer;
  FCaptioned:=aCaptioned;
  FControls:=TInterfaceList.Create;
  FOwn:=TList.Create;
  if aTop=nil then
  begin
    FTop:=Self;
    FAll:=TList.Create;
    FPanels:=TList.Create;
    FWatcher:=TOhsPanelWatcher.Create(nil);
    TOhsPanelWatcher(FWatcher).FPanel:=Self;
    FContainer.FreeNotification(FWatcher);
  end
  else
  begin
    FTop:=aTop;
    aTop.FPanels.Add(Self);
  end;
end;

destructor TOhsFresnelPanel.Destroy;
begin
  if FTop=Self then
    Kill
  else if FTop<>nil then
    FTop.FPanels.Remove(Self);
  FControls.Free;
  FOwn.Free;
  FAll.Free;
  FPanels.Free;
  if FWatcher<>nil then
  begin
    TOhsPanelWatcher(FWatcher).FPanel:=nil;
    FWatcher.Free;
  end;
  inherited Destroy;
end;

function TOhsFresnelPanel.Owner: TComponent;
begin
  Result:=FContainer.Owner;
  if Result=nil then
    Result:=FContainer;
end;

procedure TOhsFresnelPanel.ElementFreed(aComponent: TComponent);
var
  i: Integer;
  lPanel: TOhsFresnelPanel;
begin
  // only the top panel watches; anything that goes stops being usable
  for i:=0 to FAll.Count-1 do
    if TOhsFresnelControl(FAll[i]).FElement=aComponent then
      TOhsFresnelControl(FAll[i]).FElement:=nil;
  for i:=0 to FPanels.Count-1 do
  begin
    lPanel:=TOhsFresnelPanel(FPanels[i]);
    if lPanel.FContainer=aComponent then
      lPanel.FContainer:=nil;
    if lPanel.FCaptioned=aComponent then
      lPanel.FCaptioned:=nil;
  end;
  if FContainer=aComponent then
    FContainer:=nil;
  if FCaptioned=aComponent then
    FCaptioned:=nil;
end;

procedure TOhsFresnelPanel.SetGlyph(aData: Pointer; aSize, aFormat: Integer); stdcall;
var
  lPng: TBytes;
begin
  try
    if (FTop<>Self) or not Assigned(FOnGlyph) then
      Exit;
    lPng:=nil;
    if (aData<>nil) and (aSize>0) and (aFormat=OHS_GLYPH_PNG) then
    begin
      SetLength(lPng,aSize);
      Move(aData^,lPng[0],aSize);
    end;
    FOnGlyph(Self,lPng);
  except
    // a glyph that cannot be shown leaves the panel as it was
  end;
end;

procedure TOhsFresnelPanel.SetSize(aSize: Integer); stdcall;
begin
end;

procedure TOhsFresnelPanel.Kill;
var
  i: Integer;
  lRoot: TFresnelElement;
  lPanel: TOhsFresnelPanel;
begin
  if FTop<>Self then
    Exit;
  FEvents:=nil;
  FOnGlyph:=nil;
  for i:=0 to FAll.Count-1 do
  begin
    TOhsFresnelControl(FAll[i]).FTop:=nil;
    TOhsFresnelControl(FAll[i]).FElement:=nil;
  end;
  for i:=FPanels.Count-1 downto 0 do
  begin
    lPanel:=TOhsFresnelPanel(FPanels[i]);
    lPanel.FTop:=nil;
    lPanel.FContainer:=nil;
    lPanel.FCaptioned:=nil;
  end;
  FPanels.Clear;
  FAll.Clear;
  lRoot:=FContainer;
  FContainer:=nil;
  FCaptioned:=nil;
  if lRoot<>nil then
  begin
    lRoot.RemoveFreeNotification(FWatcher);
    OhsFreeElement(lRoot);
  end;
  // the controls hold the nested panels; let go of them last
  FOwn.Clear;
  FControls.Clear;
  FTop:=nil;
end;

// '<tab>/<group>': the tab, and the group; without a / the tab is 'Home'
function RibbonTab(const aCaption: string): string;
var
  lSlash: Integer;
begin
  lSlash:=Pos('/',aCaption);
  if lSlash=0 then
    Result:='Home'
  else
    Result:=Copy(aCaption,1,lSlash-1);
end;

function RibbonGroup(const aCaption: string): string;
begin
  Result:=Copy(aCaption,Pos('/',aCaption)+1,MaxInt);
end;

function TOhsFresnelPanel.AddControl(aKind: Integer; aId, aCaption: POhsChar): IOhsControl; stdcall;
var
  lControl: TOhsFresnelControl;
  lElement: TFresnelElement;
  lCaption: string;
  lSub: TOhsFresnelPanel;
  lLeft, lRight: TDiv;
begin
  Result:=nil;
  if (FTop=nil) or (FContainer=nil) then
    Exit;
  // A ribbon takes groups; a group of one buttons, toggles and a few others
  if (FMode=opmRibbon) and (aKind<>OHS_CTRL_GROUP) then
    Exit;
  if (FMode=opmRibbonGroup) and not (aKind in [OHS_CTRL_BUTTON,OHS_CTRL_CHECKBOX,OHS_CTRL_COMBOBOX,
    OHS_CTRL_EDIT,OHS_CTRL_LABEL]) then
    Exit;
  try
    lCaption:=OhsStr(aCaption);
    if aKind=OHS_CTRL_CANVAS then
    begin
      // Not on a host without one
      if OhsCanvasClass=nil then
        Exit;
      lControl:=TOhsFresnelCanvas.Create;
    end
    else
      lControl:=TOhsFresnelControl.Create;
    lControl.FTop:=FTop;
    lControl.FKind:=aKind;
    lControl.FId:=OhsStr(aId);
    case aKind of
      OHS_CTRL_LABEL:
        begin
          lElement:=TLabel.Create(Owner);
          TLabel(lElement).Caption:=lCaption;
          lElement.AddCSSClass(cOhsLabelClass);
        end;
      OHS_CTRL_BUTTON, OHS_CTRL_CHECKBOX:
        if FMode=opmRibbonGroup then
        begin
          if aKind=OHS_CTRL_CHECKBOX then
            lElement:=OhsPanelRibbon.AddButton(FContainer,lCaption,True,lControl.Toggled)
          else
            lElement:=OhsPanelRibbon.AddButton(FContainer,lCaption,False,lControl.Clicked);
          lControl.FRibbonItem:=True;
          lControl.FRibbonGroup:=FContainer;
        end
        else if aKind=OHS_CTRL_CHECKBOX then
        begin
          lElement:=TCheckBox.Create(Owner);
          TCheckBox(lElement).Caption:=lCaption;
          TCheckBox(lElement).OnChange:=lControl.Changed;
        end
        else
        begin
          lElement:=TButton.Create(Owner);
          TButton(lElement).Caption:=lCaption;
          TButton(lElement).OnClick:=lControl.Clicked;
        end;
      OHS_CTRL_EDIT:
        begin
          lElement:=TEdit.Create(Owner);
          TEdit(lElement).PlaceHolder:=lCaption;
          lElement.AddCSSClass(cOhsEditClass);
          TEdit(lElement).OnChange:=lControl.Changed;
        end;
      OHS_CTRL_MEMO:
        begin
          lElement:=TMemo.Create(Owner);
          { Without word wrap: a plugin's memo holds lines (a report, a list to fill in) in a fixed-width font,
            and a long line scrolls. Fresnel's wrap loops on a word wider than the memo (a file's path) and
            breaks long lines wrongly (XERTools planner 1.7.2, MS Project export's report). }
          TMemo(lElement).WordWrap:=False;
          TMemo(lElement).Text:=lCaption;
          lElement.AddCSSClass(cOhsMemoClass);
          TMemo(lElement).OnChange:=lControl.Changed;
        end;
      OHS_CTRL_COMBOBOX:
        begin
          lElement:=TComboBox.Create(Owner);
          lElement.AddCSSClass(cOhsComboClass);
          TComboBox(lElement).OnChange:=lControl.Changed;
        end;
      OHS_CTRL_GROUP:
        if (FMode=opmRibbon) and (OhsPanelRibbon<>nil) then
        begin
          lElement:=OhsPanelRibbon.Group(FContainer,RibbonTab(lCaption),RibbonGroup(lCaption));
          lSub:=TOhsFresnelPanel.Create(lElement,nil,FTop);
          lSub.FMode:=opmRibbonGroup;
          lControl.FSubPanel:=lSub;
        end
        else
        begin
          if FMode=opmRibbon then
            lCaption:=RibbonGroup(lCaption);
          lElement:=TGroupBox.Create(Owner);
          TGroupBox(lElement).Caption:=lCaption;
          lElement.AddCSSClass(cOhsPanelGroupClass);
          lSub:=TOhsFresnelPanel.Create(lElement,TGroupBox(lElement),FTop);
          lControl.FSubPanel:=lSub;
        end;
      OHS_CTRL_RIBBON:
        begin
          if OhsPanelRibbon<>nil then
            lElement:=OhsPanelRibbon.CreateRibbon(Owner)
          else
          begin
            lElement:=TDiv.Create(Owner);
            lElement.AddCSSClass(cOhsPanelRowClass);
          end;
          lElement.AddCSSClass(cOhsPanelRibbonClass);
          lSub:=TOhsFresnelPanel.Create(lElement,nil,FTop);
          lSub.FMode:=opmRibbon;
          lControl.FSubPanel:=lSub;
        end;
      OHS_CTRL_SPLIT:
        begin
          lElement:=TOhsSplitter.Create(Owner);
          lElement.AddCSSClass(cOhsSplitClass);
          // Each part has a box with the controls: a part takes one child only.
          lLeft:=TDiv.Create(Owner);
          lLeft.AddCSSClass(cOhsSplitPartClass);
          lLeft.Parent:=lElement[0];
          lRight:=TDiv.Create(Owner);
          lRight.AddCSSClass(cOhsSplitPartClass);
          lRight.Parent:=lElement[2];
          TOhsSplitter(lElement).SetRightWidth(cOhsSplitWidth);
          lControl.FSplitBar:=lElement[1];
          lControl.FSplitRight:=lElement[2];
          lSub:=TOhsFresnelPanel.Create(lLeft,nil,FTop);
          lSub.FMode:=opmSplit;
          lSub.FSplitRight:=lRight;
          lControl.FSubPanel:=lSub;
        end;
      OHS_CTRL_ROW:
        begin
          lElement:=TDiv.Create(Owner);
          lElement.AddCSSClass(cOhsPanelRowClass);
          lSub:=TOhsFresnelPanel.Create(lElement,nil,FTop);
          lControl.FSubPanel:=lSub;
        end;
      OHS_CTRL_LIST:
        begin
          lElement:=TListBox.Create(Owner);
          lElement.AddCSSClass(cOhsListClass);
          TListBox(lElement).OnSelectionChange:=lControl.Changed;
        end;
      OHS_CTRL_TABLE:
        begin
          lElement:=TDiv.Create(Owner);
          lElement.AddCSSClass(cOhsTableClass);
          lControl.FPicked:=-1;
        end;
      OHS_CTRL_CHART:
        begin
          lElement:=TDiv.Create(Owner);
          lElement.AddCSSClass(cOhsChartClass);
        end;
      OHS_CTRL_DRAWING:
        begin
          lElement:=TOhsDrawingView.Create(Owner);
          lElement.AddCSSClass(cOhsDrawingClass);
          TOhsDrawingView(lElement).OnClickItem:=lControl.DrawingClicked;
        end;
      OHS_CTRL_CANVAS:
        begin
          lElement:=OhsCanvasClass.Create(Owner);
          lElement.AddCSSClass(cOhsCanvasElementClass);
          TOhsCanvasView(lElement).OnEvent:=lControl.CanvasEvent;
        end;
      OHS_CTRL_COLOUR:
        begin
          lElement:=OhsColourClass.Create(Owner);
          TOhsColourView(lElement).OnChange:=lControl.Changed;
        end;
      OHS_CTRL_TREE:
        begin
          lElement:=TOhsTreeView.Create(Owner);
          lElement.AddCSSClass(cOhsTreeClass);
          TOhsTreeView(lElement).OnPicked:=lControl.Changed;
        end;
      OHS_CTRL_PROPERTIES:
        begin
          lElement:=TOhsPropertyView.Create(Owner);
          lElement.AddCSSClass(cOhsPropertiesClass);
          TOhsPropertyView(lElement).OnChange:=lControl.Changed;
        end;
      OHS_CTRL_PROGRESS:
        begin
          lElement:=TDiv.Create(Owner);
          lElement.AddCSSClass(cOhsProgressClass);
          lControl.FProgressText:=TLabel.Create(Owner);
          lControl.FProgressText.Caption:=lCaption;
          lControl.FProgressText.AddCSSClass(cOhsLabelClass);
          lControl.FProgressText.Parent:=lElement;
          lControl.FProgressBar:=TProgressBar.Create(Owner);
          lControl.FProgressBar.Min:=0;
          lControl.FProgressBar.Max:=1;
          lControl.FProgressBar.Position:=0;
          lControl.FProgressBar.AddCSSClass(cOhsProgressBarClass);
          lControl.FProgressBar.Parent:=lElement;
        end;
    else
      lControl.Free;
      Exit;
    end;
    lElement.AddCSSClass(cOhsPluginClass);
    case FMode of
      // the ribbon made its groups and buttons where they go
      opmRibbon: ;
      opmRibbonGroup:
        if not lControl.FRibbonItem then
          OhsPanelRibbon.AddControl(FContainer,lElement);
      opmSplit:
        if FControls.Count=0 then
          lElement.Parent:=FContainer
        else
          lElement.Parent:=FSplitRight;
    else
      lElement.Parent:=FContainer;
      if aKind in [OHS_CTRL_CANVAS,OHS_CTRL_TREE,OHS_CTRL_PROPERTIES] then
        FContainer.AddCSSClass(cOhsTallRowClass);
    end;
    lControl.FElement:=lElement;
    lElement.FreeNotification(FTop.FWatcher);
    FTop.FAll.Add(lControl);
    Result:=lControl;
    FControls.Add(Result);
    FOwn.Add(lControl);
  except
    Result:=nil;
  end;
end;

function TOhsFresnelPanel.FindControl(aId: POhsChar): IOhsControl; stdcall;
var
  i: Integer;
  lId: string;
begin
  Result:=nil;
  if FTop=nil then
    Exit;
  lId:=OhsStr(aId);
  for i:=0 to FTop.FAll.Count-1 do
    if SameText(TOhsFresnelControl(FTop.FAll[i]).FId,lId) then
      Exit(TOhsFresnelControl(FTop.FAll[i]));
end;

procedure TOhsFresnelPanel.NotifyClosed;
var
  lEvents: IOhsControlEvents;
begin
  if FTop=nil then
    Exit;
  lEvents:=FTop.FEvents;
  if lEvents=nil then
    Exit;
  OhsEnterCall;
  try
    try
      lEvents.ControlEvent(nil,OHS_EVT_CLOSE);
    except
    end;
  finally
    OhsLeaveCall;
  end;
end;

procedure TOhsFresnelPanel.SetEvents(const aEvents: IOhsControlEvents); stdcall;
begin
  if FTop<>nil then
    FTop.FEvents:=aEvents;
end;

procedure TOhsFresnelPanel.SetCaption(aCaption: POhsChar); stdcall;
begin
  if FCaptioned<>nil then
    FCaptioned.Caption:=OhsStr(aCaption);
end;

procedure TOhsFresnelPanel.Clear; stdcall;
var
  i: Integer;
  lControl: TOhsFresnelControl;
  lElement: TFresnelElement;
begin
  if FTop=nil then
    Exit;
  for i:=FOwn.Count-1 downto 0 do
  begin
    lControl:=TOhsFresnelControl(FOwn[i]);
    lElement:=lControl.FElement;
    lControl.FElement:=nil;
    lControl.FTop:=nil;
    FTop.FAll.Remove(lControl);
    if lElement<>nil then
    begin
      lElement.RemoveFreeNotification(FTop.FWatcher);
      case FMode of
        // the groups of a ribbon go with the ribbon
        opmRibbon: ;
        opmRibbonGroup: OhsPanelRibbon.RemoveItem(FContainer,lElement);
      else
        OhsFreeElement(lElement);
      end;
    end;
  end;
  FOwn.Clear;
  FControls.Clear;
end;

{ TOhsPanelAdapter }

constructor TOhsPanelAdapter.Create(const aId: string; aContainer: TFresnelElement);
begin
  inherited Create;
  FId:=aId;
  FContainer:=aContainer;
  Watch(FContainer);
end;

destructor TOhsPanelAdapter.Destroy;
begin
  inherited Destroy;
  Unwatch(FContainer);
end;

procedure TOhsPanelAdapter.ComponentFreed(aComponent: TComponent);
begin
  if aComponent=FContainer then
    FContainer:=nil;
end;

function TOhsPanelAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=(FContainer<>nil) and (aLocation.Kind='panel') and SameText(aLocation.Target,FId);
end;

procedure TOhsPanelAdapter.Add(aItem: TOhsContribution);
begin
  // commands and columns have no place in a panel area
end;

function TOhsPanelAdapter.CreatePanel(aItem: TOhsContribution): IOhsPanel;
var
  lBox: TGroupBox;
  lDiv: TDiv;
  lPanel: TOhsFresnelPanel;
  lOwner: TComponent;
begin
  Result:=nil;
  if FContainer=nil then
    Exit;
  lOwner:=FContainer.Owner;
  if aItem.Caption<>'' then
  begin
    lBox:=TGroupBox.Create(lOwner);
    lBox.Caption:=aItem.Caption;
    lBox.AddCSSClass(cOhsPanelClass);
    lBox.AddCSSClass(cOhsPluginClass);
    lBox.Parent:=FContainer;
    lPanel:=TOhsFresnelPanel.Create(lBox,lBox,nil);
  end
  else
  begin
    lDiv:=TDiv.Create(lOwner);
    lDiv.AddCSSClass(cOhsPanelClass);
    lDiv.AddCSSClass(cOhsPluginClass);
    lDiv.Parent:=FContainer;
    lPanel:=TOhsFresnelPanel.Create(lDiv,nil,nil);
  end;
  aItem.Element:=lPanel.Container;
  aItem.Data:=lPanel;
  Result:=lPanel;
end;

procedure TOhsPanelAdapter.Remove(aItem: TOhsContribution);
begin
  if aItem.Data is TOhsFresnelPanel then
    TOhsFresnelPanel(aItem.Data).Kill;
  aItem.Element:=nil;
  aItem.Data:=nil;
end;

end.
