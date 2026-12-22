{ ohsPluginFramework - ready made implementations of the API interfaces.

  Plugins use these to write commands, event handlers and cell providers with
  ordinary method pointers instead of implementing the interfaces by hand. The host
  side uses TOhsContext too. Every call coming in from the other module is guarded,
  so an exception never crosses the library boundary.

  Only the FCL is used: a plugin built on this unit links no UI library. }
unit ohs.plugin.helpers;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
  {$INTERFACES COM}
{$ENDIF}

interface

uses
  Classes, SysUtils, ohs.plugin.api;

{ A string from the other side of the boundary as a Pascal string. }
function OhsStr(aValue: POhsChar): string;
// A context value as a string; '' when there is no context
function OhsContextValue(const aContext: IOhsContext; const aKey: string): string;

type
  TOhsBytes = array of Byte;

  { IOhsContext over a list of name=value pairs. }
  TOhsContext = class(TInterfacedObject, IOhsContext)
  private
    FValues: TStringList;
    FLastKey: string;
    FLastValue: string;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetValue(const aKey, aValue: string);
    procedure AddFrom(const aContext: IOhsContext);
    // IOhsContext
    function GetCount: Integer; stdcall;
    function GetKey(aIndex: Integer): POhsChar; stdcall;
    function GetValue(aKey: POhsChar): POhsChar; stdcall;
    property Values: TStringList read FValues;
  end;

  TOhsCommand = class;
  TOhsCommandEvent = procedure(Sender: TOhsCommand; const aContext: IOhsContext) of object;

  { IOhsCommand with properties. After changing Caption, Enabled, Checked or the
    glyph of a command that is already shown, call Changed so the host updates it. }
  TOhsCommand = class(TInterfacedObject, IOhsCommand)
  private
    FId: string;
    FCaption: string;
    FHint: string;
    FKind: Integer;
    FEnabled: Boolean;
    FChecked: Boolean;
    FVisible: Boolean;
    FGlyph: TOhsBytes;
    FUI: IOhsUI;
    FOnExecute: TOhsCommandEvent;
    FTag: PtrInt;
  public
    constructor Create(const aId, aCaption: string; aOnExecute: TOhsCommandEvent = nil;
      aKind: Integer = OHS_CMD_BUTTON);
    // Tells the host to read caption, glyph and state again. Needs UI to be set,
    // which TOhsPlugin.AddCommand does.
    procedure Changed;
    procedure SetGlyphPNG(const aData: array of Byte);
    procedure LoadGlyphPNG(const aFileName: string);
    // IOhsCommand
    function GetId: POhsChar; stdcall;
    function GetCaption: POhsChar; stdcall;
    function GetHint: POhsChar; stdcall;
    function GetKind: Integer; stdcall;
    function GetState: Integer; stdcall;
    function GetGlyph(out aData: Pointer; out aSize: Integer): Integer; stdcall;
    procedure Execute(const aContext: IOhsContext); stdcall;
    property Id: string read FId;
    property Caption: string read FCaption write FCaption;
    property Hint: string read FHint write FHint;
    property Kind: Integer read FKind write FKind;
    property Enabled: Boolean read FEnabled write FEnabled;
    property Checked: Boolean read FChecked write FChecked;
    property Visible: Boolean read FVisible write FVisible;
    property UI: IOhsUI read FUI write FUI;
    property Tag: PtrInt read FTag write FTag;
    property OnExecute: TOhsCommandEvent read FOnExecute write FOnExecute;
  end;

  TOhsHostEvent = procedure(const aEvent: string; const aContext: IOhsContext) of object;

  { IOhsEventSink calling a method. }
  TOhsEventSink = class(TInterfacedObject, IOhsEventSink)
  private
    FHandler: TOhsHostEvent;
  public
    constructor Create(aHandler: TOhsHostEvent);
    procedure HandleEvent(aEvent: POhsChar; const aContext: IOhsContext); stdcall;
  end;

  TOhsCellTextEvent = function(const aRow: IOhsContext; const aField: string): string of object;

  { IOhsCellProvider calling a method. }
  TOhsCellProvider = class(TInterfacedObject, IOhsCellProvider)
  private
    FHandler: TOhsCellTextEvent;
    FText: string;
  public
    constructor Create(aHandler: TOhsCellTextEvent);
    function GetCellText(const aRow: IOhsContext; aField: POhsChar): POhsChar; stdcall;
  end;

  TOhsFieldTextEvent = function(const aField: string; aRecord, aDecimals: Integer): string of object;
  TOhsFieldNumberEvent = function(const aField: string; aRecord: Integer; out aValue: Double): Boolean of object;
  TOhsFieldTotalEvent = function(const aField: string; aValue: Double): string of object;

  { IOhsFieldProvider calling methods. Without aNumber a field has no values to
    compare (a text field); without aTotal the host writes totals itself. }
  TOhsFieldProvider = class(TInterfacedObject, IOhsFieldProvider)
  private
    FText: TOhsFieldTextEvent;
    FNumber: TOhsFieldNumberEvent;
    FTotal: TOhsFieldTotalEvent;
    FValue: string;
  public
    constructor Create(aText: TOhsFieldTextEvent; aNumber: TOhsFieldNumberEvent = nil;
      aTotal: TOhsFieldTotalEvent = nil);
    function GetFieldText(aField: POhsChar; aRecord, aDecimals: Integer): POhsChar; stdcall;
    function GetFieldNumber(aField: POhsChar; aRecord: Integer; out aValue: Double): LongBool; stdcall;
    function GetTotalText(aField: POhsChar; aValue: Double): POhsChar; stdcall;
  end;

  { Reads a record set by field name. Count is 0 when there is none. }
  TOhsRecordReader = class
  private
    FRecords: IOhsRecords;
    FNames: TStringList;
    function Field(const aName: string): Integer;
  public
    constructor Create(const aRecords: IOhsRecords);
    destructor Destroy; override;
    function Count: Integer;
    function Text(aRecord: Integer; const aField: string): string;
    function Number(aRecord: Integer; const aField: string): Double;
    function RecordNumber(aRecord: Integer): Integer;
    // The first record whose aField has the text aValue (ignoring case); -1 for none
    function Find(const aField, aValue: string): Integer;
    property Records: IOhsRecords read FRecords;
  end;

  // The amounts of a series by periods of aPeriod (OHS_PERIOD_*) over the days the chart
  // shows: the text IOhsSeriesProvider.GetSeries returns, built with OhsSeriesLine.
  TOhsSeriesEvent = function(aPeriod: Integer; aFirstDay, aLastDay: TDateTime): string of object;

  { IOhsSeriesProvider calling a method. }
  TOhsSeriesProvider = class(TInterfacedObject, IOhsSeriesProvider)
  private
    FHandler: TOhsSeriesEvent;
    FText: string;
  public
    constructor Create(aHandler: TOhsSeriesEvent);
    function GetSeries(aPeriod: Integer; aFirstDay, aLastDay: POhsChar): POhsChar; stdcall;
  end;

  TOhsControlEventProc = procedure(const aControl: IOhsControl; aEvent: Integer) of object;

  { IOhsControlEvents calling a method. }
  TOhsControlEvents = class(TInterfacedObject, IOhsControlEvents)
  private
    FHandler: TOhsControlEventProc;
  public
    constructor Create(aHandler: TOhsControlEventProc);
    procedure ControlEvent(const aControl: IOhsControl; aEvent: Integer); stdcall;
  end;

  { A base for plugins. Override DoInitialize to add commands and panels, and
    DoFinalize to let go of what you keep. Host is valid between the two. }
  TOhsTimerEvent = procedure(aHandle: Integer) of object;

  { A timer's tick as a method (IOhsTimers). }
  TOhsTimerSink = class(TInterfacedObject, IOhsTimerSink)
  private
    FHandler: TOhsTimerEvent;
  public
    constructor Create(aHandler: TOhsTimerEvent);
    procedure Tick(aHandle: Integer); stdcall;
  end;

  // The number of pages for a body aWidthMm by aHeightMm, and page aIndex of them (IOhsPrintSource)
  TOhsPageCountEvent = function(aWidthMm, aHeightMm: Double): Integer of object;
  TOhsPageEvent = function(aIndex: Integer; aWidthMm, aHeightMm: Double): string of object;

  { Pages to print as two methods (IOhsPrintSource). }
  TOhsPrintPages = class(TInterfacedObject, IOhsPrintSource)
  private
    FOnCount: TOhsPageCountEvent;
    FOnPage: TOhsPageEvent;
    FValue: UTF8String;
  public
    constructor Create(aOnCount: TOhsPageCountEvent; aOnPage: TOhsPageEvent);
    function PageCount(aWidthMm, aHeightMm: Double): Integer; stdcall;
    function Page(aIndex: Integer; aWidthMm, aHeightMm: Double): POhsChar; stdcall;
  end;

  // The paper of page aIndex in millimetres (IOhsScenePages)
  TOhsPageSizeEvent = procedure(aIndex: Integer; out aWidthMm, aHeightMm: Double) of object;

  { Pages to print as scenes, each on its own paper, as three methods (IOhsScenePages). }
  TOhsScenePages = class(TOhsPrintPages, IOhsScenePages)
  private
    FOnSize: TOhsPageSizeEvent;
  public
    constructor Create(aOnCount: TOhsPageCountEvent; aOnPage: TOhsPageEvent; aOnSize: TOhsPageSizeEvent);
    function PageSize(aIndex: Integer; out aWidthMm, aHeightMm: Double): LongBool; stdcall;
  end;

  { What to put on the clipboard: Add a format after another, best first (IOhsClipboardData). }
  TOhsClipboardData = class(TInterfacedObject, IOhsClipboardData)
  private
    FFormats: array of string;
    FData: array of TOhsBytes;
  public
    // aFormat: OHS_CLIP_*
    procedure Add(const aFormat: string; const aData: array of Byte);
    procedure AddText(const aFormat, aText: string);
    function GetFormatCount: Integer; stdcall;
    function GetFormat(aIndex: Integer): POhsChar; stdcall;
    function GetData(aIndex: Integer; out aData: Pointer; out aSize: Integer): LongBool; stdcall;
  end;

  TOhsPlugin = class(TInterfacedObject, IOhsPlugin)
  private
    FTimers: array of Integer;
    FHost: IOhsHost;
    FInfo: TStringList;
    FInfoValue: string;
    FSubscriptions: array of Integer;
    FCommands: TInterfaceList; // keeps the commands alive
    FCommandObjects: TList;
    FFields: array of Integer;
  protected
    procedure DoInitialize; virtual; abstract;
    procedure DoFinalize; virtual;
    procedure SetInfo(const aKey, aValue: string);
  public
    constructor Create(const aId, aName, aVersion: string);
    destructor Destroy; override;
    // Shortcuts to the host, safe to call when the host has no such location.
    function AddCommand(const aLocation: string; aCommand: TOhsCommand;
      aSize: Integer = OHS_SIZE_DEFAULT; aOrder: Integer = 100): Integer;
    function AddPanel(const aLocation, aCaption: string; out aPanel: IOhsPanel): Integer;
    function AddColumn(const aLocation, aTitle, aField: string; aWidth: Integer;
      aHandler: TOhsCellTextEvent): Integer;
    function Subscribe(const aEvent: string; aHandler: TOhsHostEvent): Integer;
    function HasLocation(const aLocation: string): Boolean;
    procedure ShowMessage(const aText: string; aKind: Integer = OHS_MSG_INFO);
    procedure Log(const aText: string);
    // The host's data and fields; nil when the host has none (IOhsDataAccess, IOhsFields)
    function Data: IOhsDataAccess;
    function Fields: IOhsFields;
    // A record set; aFilter in pairs: field or parameter, value. nil when there is none.
    function OpenRecords(const aName: string; const aFilter: array of string): IOhsRecords;
    // The data version of the host; 0 when it lends none
    function DataVersion: Integer;
    // A field of the records of aRecordSet; it goes when the plugin is finalized
    function AddField(const aRecordSet, aKey, aTitle: string; aKind, aWidth: Integer;
      aText: TOhsFieldTextEvent; aNumber: TOhsFieldNumberEvent = nil; aTotal: TOhsFieldTotalEvent = nil): Integer;
    procedure FieldsChanged;
    // Values of the plugin's own in the host's document (IOhsStore), as JSON text; nil, '' and
    // False on a host without one
    function Store: IOhsStore;
    function StoredValue(const aKey: string): string;
    function StoreValue(const aKey, aJson: string): Boolean;
    // Changes the host's records (IOhsDataWrite): '' when done, otherwise why not
    function WriteRecords(const aRecordSet, aChange: string): string;
    function SetKeyOptions(const aKey: string; aOptions: Integer): Boolean;
    // A series under the bars of a chart (IOhsSeries), such as at 'gantt:main'; 0 when the
    // host has none there. Shown with ShowSeries; it goes when the plugin is finalized.
    function AddSeries(const aLocation, aTitle: string; aHandler: TOhsSeriesEvent): Integer;
    procedure ShowSeries(aHandle: Integer; aShow: Boolean);
    procedure SeriesChanged(aHandle: Integer);
    // The plugin's preferences for the user (IOhsPreferences), as JSON text; '' and False
    // on a host without them
    function Preference(const aKey: string): string;
    function SetPreference(const aKey, aJson: string): Boolean;
    // Asks the user for a file to save to or to open (IOhsDialogs); '' when cancelled or the
    // host has no dialogs
    function FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
    // What the host says of itself (IOhsHost.GetInfo, OHS_HOST_*); '' before Initialize
    function HostInfo(const aKey: string): string;
    // The host's feature level (OHS_API_LEVEL): 1 for a host that gives none
    function ApiLevel: Integer;
    // True when the host runs with no user to answer (OHS_HOST_BATCH)
    function Batch: Boolean;
    // An option the user gave the host for plugins (OHS_HOST_OPTION); '' when not given
    function Option(const aKey: string): string;
    // A timer of the host (IOhsTimers) that calls aHandler on the thread of the user
    // interface; 0 when the host has none. It stops when the plugin is finalized.
    function StartTimer(aIntervalMs: Integer; aHandler: TOhsTimerEvent): Integer;
    procedure StopTimer(aHandle: Integer);
    // True when the host prints for plugins (IOhsPrint)
    function CanPrint: Boolean;
    // The host's print preview of aSource's pages; False when the host does not print
    function PrintPreview(const aTitle: string; const aSource: IOhsPrintSource): Boolean;
    // aSource's pages as PDF on the host's paper: '' when written, otherwise why not
    function ExportPdf(const aTitle: string; const aSource: IOhsPrintSource; const aFileName: string): string;
    // Puts aData on the clipboard (IOhsClipboard): '' when done, otherwise why not
    function PutClipboard(const aData: IOhsClipboardData): string;
    // Page aPage (from 0) of aSource, scene pages, as aFormat (OHS_CLIP_PNG or OHS_CLIP_SVG) in a
    // file (IOhsPagePictures): '' when written, otherwise why not
    function ExportPicture(const aSource: IOhsPrintSource; aPage: Integer; const aFormat, aFileName: string;
      aDpi: Integer = 300; aTransparent: Boolean = False): string;
    // Page aPage of aSource on the clipboard, as a picture: '' when done, otherwise why not
    function CopyPage(const aSource: IOhsPrintSource; aPage: Integer): string;
    // Something went wrong in a batch run (OHS_EVENT_BATCH, IOhsBatchReport): what, where, why, and how to
    // put it right. False on a host without a report: then it is for the log.
    function ReportProblem(const aWhat, aWhere, aWhy, aFix: string): Boolean;
    // IOhsPlugin
    function GetInfo(aKey: POhsChar): POhsChar; stdcall;
    function Initialize(const aHost: IOhsHost): LongBool; stdcall;
    procedure Finalize; stdcall;
    property Host: IOhsHost read FHost;
  end;

function OhsLoadFileBytes(const aFileName: string): TOhsBytes;
function OhsBytesOf(const aData: array of Byte): TOhsBytes;
// The canvas of a control of OHS_CTRL_CANVAS; nil when it is none
function OhsCanvasOf(const aControl: IOhsControl): IOhsCanvas;
// Gives a panel or a control the PNG file aFileName as its glyph (IOhsControlLook, level 5): the
// icon of a window for the panel of one. False when it has no look, or the file is not there.
function OhsSetPanelGlyph(const aTarget: IUnknown; const aFileName: string): Boolean;

// Tells the host about the exception being handled, through IOhsHost.Log (OHS_LOG_EXCEPTION),
// with aWhere and the plugin's call stack: call it in an except block. The helpers below do so
// wherever they keep an exception from the host. The same exception at the same place is told
// once, and no more than a hundred in all; nothing before the plugin is initialized. Never raises.
procedure OhsReportException(const aWhere: string);

implementation

uses
  ohs.plugin.data;

var
  // The plugin of this module while the host has it (Initialize to Finalize): its Log reaches the host.
  GOhsPlugin: TOhsPlugin = nil;
  // What OhsReportException told already: where and what.
  GReported: TStringList = nil;

const
  cMaxReported = 100;

procedure OhsReportException(const aWhere: string);
var
  lObject: TObject;
  lText: string;
  lFrames: PCodePointer;
  i: Integer;
begin
  try
    if GOhsPlugin=nil then
      Exit;
    lObject:=ExceptObject;
    if lObject is EAbort then
      Exit;
    if lObject is Exception then
      lText:=lObject.ClassName+': '+Exception(lObject).Message
    else if lObject<>nil then
      lText:=lObject.ClassName
    else
      lText:='(no exception object)';
    if GReported=nil then
      GReported:=TStringList.Create;
    if (GReported.IndexOf(aWhere+'|'+lText)>=0) or (GReported.Count>=cMaxReported) then
      Exit;
    GReported.Add(aWhere+'|'+lText);
    lText:=OHS_LOG_EXCEPTION+lText+LineEnding+OHS_LOG_WHERE+aWhere+LineEnding+'  '+BackTraceStrFunc(ExceptAddr);
    lFrames:=ExceptFrames;
    for i:=0 to ExceptFrameCount-1 do
      lText:=lText+LineEnding+'  '+BackTraceStrFunc(lFrames[i]);
    GOhsPlugin.Log(lText);
  except
    // Telling about an exception must not make another one.
  end;
end;

function OhsStr(aValue: POhsChar): string;
begin
  if aValue=nil then
    Result:=''
  else
    Result:=string(UTF8String(aValue));
end;

function OhsContextValue(const aContext: IOhsContext; const aKey: string): string;
begin
  if aContext=nil then
    Exit('');
  Result:=OhsStr(aContext.GetValue(POhsChar(UTF8String(aKey))));
end;

function OhsLoadFileBytes(const aFileName: string): TOhsBytes;
var
  lStream: TFileStream;
begin
  Result:=nil;
  if not FileExists(aFileName) then
    Exit;
  lStream:=TFileStream.Create(aFileName,fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result,lStream.Size);
    if Length(Result)>0 then
      lStream.ReadBuffer(Result[0],Length(Result));
  finally
    lStream.Free;
  end;
end;

function OhsBytesOf(const aData: array of Byte): TOhsBytes;
begin
  Result:=nil;
  SetLength(Result,Length(aData));
  if Length(aData)>0 then
    Move(aData[0],Result[0],Length(aData));
end;

{ TOhsContext }

constructor TOhsContext.Create;
begin
  inherited Create;
  FValues:=TStringList.Create;
end;

destructor TOhsContext.Destroy;
begin
  FValues.Free;
  inherited Destroy;
end;

procedure TOhsContext.SetValue(const aKey, aValue: string);
begin
  FValues.Values[aKey]:=aValue;
  // Values[] deletes the pair on '', keep the key so a reader can see it is known
  if (aValue='') and (FValues.IndexOfName(aKey)<0) then
    FValues.Add(aKey+'=');
end;

procedure TOhsContext.AddFrom(const aContext: IOhsContext);
var
  i: Integer;
  lKey: string;
begin
  if aContext=nil then
    Exit;
  for i:=0 to aContext.GetCount-1 do
  begin
    lKey:=OhsStr(aContext.GetKey(i));
    SetValue(lKey,OhsStr(aContext.GetValue(POhsChar(UTF8String(lKey)))));
  end;
end;

function TOhsContext.GetCount: Integer; stdcall;
begin
  Result:=FValues.Count;
end;

function TOhsContext.GetKey(aIndex: Integer): POhsChar; stdcall;
begin
  if (aIndex<0) or (aIndex>=FValues.Count) then
    FLastKey:=''
  else
    FLastKey:=FValues.Names[aIndex];
  Result:=POhsChar(FLastKey);
end;

function TOhsContext.GetValue(aKey: POhsChar): POhsChar; stdcall;
begin
  FLastValue:=FValues.Values[OhsStr(aKey)];
  Result:=POhsChar(FLastValue);
end;

{ TOhsCommand }

constructor TOhsCommand.Create(const aId, aCaption: string; aOnExecute: TOhsCommandEvent;
  aKind: Integer);
begin
  inherited Create;
  FId:=aId;
  FCaption:=aCaption;
  FOnExecute:=aOnExecute;
  FKind:=aKind;
  FEnabled:=True;
  FVisible:=True;
end;

procedure TOhsCommand.Changed;
begin
  if FUI<>nil then
    FUI.CommandChanged(Self);
end;

procedure TOhsCommand.SetGlyphPNG(const aData: array of Byte);
begin
  FGlyph:=OhsBytesOf(aData);
end;

procedure TOhsCommand.LoadGlyphPNG(const aFileName: string);
begin
  FGlyph:=OhsLoadFileBytes(aFileName);
end;

function TOhsCommand.GetId: POhsChar; stdcall;
begin
  Result:=POhsChar(FId);
end;

function TOhsCommand.GetCaption: POhsChar; stdcall;
begin
  Result:=POhsChar(FCaption);
end;

function TOhsCommand.GetHint: POhsChar; stdcall;
begin
  Result:=POhsChar(FHint);
end;

function TOhsCommand.GetKind: Integer; stdcall;
begin
  Result:=FKind;
end;

function TOhsCommand.GetState: Integer; stdcall;
begin
  Result:=0;
  if not FEnabled then
    Result:=Result or OHS_STATE_DISABLED;
  if FChecked then
    Result:=Result or OHS_STATE_CHECKED;
  if not FVisible then
    Result:=Result or OHS_STATE_HIDDEN;
end;

function TOhsCommand.GetGlyph(out aData: Pointer; out aSize: Integer): Integer; stdcall;
begin
  aSize:=Length(FGlyph);
  if aSize=0 then
  begin
    aData:=nil;
    Exit(OHS_GLYPH_NONE);
  end;
  aData:=@FGlyph[0];
  Result:=OHS_GLYPH_PNG;
end;

procedure TOhsCommand.Execute(const aContext: IOhsContext); stdcall;
begin
  try
    if FKind=OHS_CMD_TOGGLE then
      FChecked:=not FChecked;
    if Assigned(FOnExecute) then
      FOnExecute(Self,aContext);
  except
    // never let an exception reach the host; tell it instead
    OhsReportException('command '+FId);
  end;
end;

{ TOhsEventSink }

constructor TOhsEventSink.Create(aHandler: TOhsHostEvent);
begin
  inherited Create;
  FHandler:=aHandler;
end;

procedure TOhsEventSink.HandleEvent(aEvent: POhsChar; const aContext: IOhsContext); stdcall;
begin
  try
    if Assigned(FHandler) then
      FHandler(OhsStr(aEvent),aContext);
  except
    OhsReportException('event '+OhsStr(aEvent));
  end;
end;

{ TOhsTimerSink }

constructor TOhsTimerSink.Create(aHandler: TOhsTimerEvent);
begin
  inherited Create;
  FHandler:=aHandler;
end;

procedure TOhsTimerSink.Tick(aHandle: Integer); stdcall;
begin
  try
    if Assigned(FHandler) then
      FHandler(aHandle);
  except
    OhsReportException('timer');
  end;
end;

{ TOhsCellProvider }

constructor TOhsCellProvider.Create(aHandler: TOhsCellTextEvent);
begin
  inherited Create;
  FHandler:=aHandler;
end;

function TOhsCellProvider.GetCellText(const aRow: IOhsContext; aField: POhsChar): POhsChar; stdcall;
begin
  try
    if Assigned(FHandler) then
      FText:=FHandler(aRow,OhsStr(aField))
    else
      FText:='';
  except
    FText:='';
    OhsReportException('cell '+OhsStr(aField));
  end;
  Result:=POhsChar(FText);
end;

{ TOhsSeriesProvider }

constructor TOhsSeriesProvider.Create(aHandler: TOhsSeriesEvent);
begin
  inherited Create;
  FHandler:=aHandler;
end;

function TOhsSeriesProvider.GetSeries(aPeriod: Integer; aFirstDay, aLastDay: POhsChar): POhsChar; stdcall;
var
  lFirst, lLast: Double;
begin
  try
    if Assigned(FHandler) and OhsTryDate(OhsStr(aFirstDay),lFirst) and OhsTryDate(OhsStr(aLastDay),lLast) then
      FText:=FHandler(aPeriod,lFirst,lLast)
    else
      FText:='';
  except
    FText:='';
    OhsReportException('series');
  end;
  Result:=POhsChar(FText);
end;

{ TOhsControlEvents }

constructor TOhsControlEvents.Create(aHandler: TOhsControlEventProc);
begin
  inherited Create;
  FHandler:=aHandler;
end;

procedure TOhsControlEvents.ControlEvent(const aControl: IOhsControl; aEvent: Integer); stdcall;
begin
  try
    if Assigned(FHandler) then
      FHandler(aControl,aEvent);
  except
    OhsReportException('control event '+IntToStr(aEvent));
  end;
end;

{ TOhsFieldProvider }

constructor TOhsFieldProvider.Create(aText: TOhsFieldTextEvent; aNumber: TOhsFieldNumberEvent;
  aTotal: TOhsFieldTotalEvent);
begin
  inherited Create;
  FText:=aText;
  FNumber:=aNumber;
  FTotal:=aTotal;
end;

function TOhsFieldProvider.GetFieldText(aField: POhsChar; aRecord, aDecimals: Integer): POhsChar; stdcall;
begin
  try
    if Assigned(FText) then
      FValue:=FText(OhsStr(aField),aRecord,aDecimals)
    else
      FValue:='';
  except
    FValue:='';
    OhsReportException('field '+OhsStr(aField));
  end;
  Result:=POhsChar(FValue);
end;

function TOhsFieldProvider.GetFieldNumber(aField: POhsChar; aRecord: Integer; out aValue: Double): LongBool; stdcall;
begin
  aValue:=0;
  Result:=False;
  try
    if Assigned(FNumber) then
      Result:=FNumber(OhsStr(aField),aRecord,aValue);
  except
    aValue:=0;
    Result:=False;
    OhsReportException('field number '+OhsStr(aField));
  end;
end;

function TOhsFieldProvider.GetTotalText(aField: POhsChar; aValue: Double): POhsChar; stdcall;
begin
  try
    if Assigned(FTotal) then
      FValue:=FTotal(OhsStr(aField),aValue)
    else
      FValue:='';
  except
    FValue:='';
    OhsReportException('field total '+OhsStr(aField));
  end;
  Result:=POhsChar(FValue);
end;

{ TOhsRecordReader }

constructor TOhsRecordReader.Create(const aRecords: IOhsRecords);
begin
  inherited Create;
  FRecords:=aRecords;
  FNames:=TStringList.Create;
  FNames.CaseSensitive:=False;
end;

destructor TOhsRecordReader.Destroy;
begin
  FNames.Free;
  FRecords:=nil;
  inherited Destroy;
end;

function TOhsRecordReader.Field(const aName: string): Integer;
var
  i: Integer;
begin
  i:=FNames.IndexOf(aName);
  if i>=0 then
    Exit(PtrInt(FNames.Objects[i]));
  if FRecords=nil then
    Result:=-1
  else
    Result:=FRecords.FieldIndex(POhsChar(UTF8String(aName)));
  FNames.AddObject(aName,TObject(PtrInt(Result)));
end;

function TOhsRecordReader.Count: Integer;
begin
  if FRecords=nil then
    Result:=0
  else
    Result:=FRecords.GetRecordCount;
end;

function TOhsRecordReader.Text(aRecord: Integer; const aField: string): string;
var
  f: Integer;
begin
  f:=Field(aField);
  if f<0 then
    Result:=''
  else
    Result:=OhsStr(FRecords.GetText(aRecord,f));
end;

function TOhsRecordReader.Number(aRecord: Integer; const aField: string): Double;
var
  f: Integer;
begin
  f:=Field(aField);
  if f<0 then
    Result:=0
  else
    Result:=FRecords.GetNumber(aRecord,f);
end;

function TOhsRecordReader.RecordNumber(aRecord: Integer): Integer;
begin
  if FRecords=nil then
    Result:=-1
  else
    Result:=FRecords.GetRecordNumber(aRecord);
end;

function TOhsRecordReader.Find(const aField, aValue: string): Integer;
var
  f: Integer;
begin
  f:=Field(aField);
  if f>=0 then
    for Result:=0 to Count-1 do
      if SameText(OhsStr(FRecords.GetText(Result,f)),aValue) then
        Exit;
  Result:=-1;
end;

{ TOhsPlugin }

constructor TOhsPlugin.Create(const aId, aName, aVersion: string);
begin
  inherited Create;
  FInfo:=TStringList.Create;
  FCommands:=TInterfaceList.Create;
  FCommandObjects:=TList.Create;
  SetInfo(OHS_INFO_ID,aId);
  SetInfo(OHS_INFO_NAME,aName);
  SetInfo(OHS_INFO_VERSION,aVersion);
end;

destructor TOhsPlugin.Destroy;
begin
  if GOhsPlugin=Self then
    GOhsPlugin:=nil;
  FCommandObjects.Free;
  FCommands.Free;
  FInfo.Free;
  inherited Destroy;
end;

procedure TOhsPlugin.DoFinalize;
begin
end;

procedure TOhsPlugin.SetInfo(const aKey, aValue: string);
begin
  FInfo.Values[aKey]:=aValue;
end;

function TOhsPlugin.AddCommand(const aLocation: string; aCommand: TOhsCommand;
  aSize: Integer; aOrder: Integer): Integer;
begin
  Result:=0;
  if FHost=nil then
    Exit;
  aCommand.UI:=FHost.UI;
  // keep the object alive for as long as the plugin is, also when the host has no such location
  FCommands.Add(IOhsCommand(aCommand));
  FCommandObjects.Add(aCommand);
  Result:=FHost.UI.AddCommand(POhsChar(UTF8String(aLocation)),aCommand,aSize,aOrder);
end;

function TOhsPlugin.AddPanel(const aLocation, aCaption: string; out aPanel: IOhsPanel): Integer;
begin
  aPanel:=nil;
  Result:=0;
  if FHost<>nil then
    Result:=FHost.UI.AddPanel(POhsChar(UTF8String(aLocation)),POhsChar(UTF8String(aCaption)),aPanel);
end;

function TOhsPlugin.AddColumn(const aLocation, aTitle, aField: string; aWidth: Integer;
  aHandler: TOhsCellTextEvent): Integer;
var
  lProvider: IOhsCellProvider;
begin
  Result:=0;
  if FHost=nil then
    Exit;
  // Held here, so one the host refuses is freed again: a const parameter counts no reference.
  lProvider:=TOhsCellProvider.Create(aHandler);
  Result:=FHost.UI.AddColumn(POhsChar(UTF8String(aLocation)),POhsChar(UTF8String(aTitle)),
    POhsChar(UTF8String(aField)),aWidth,lProvider);
end;

function TOhsPlugin.Subscribe(const aEvent: string; aHandler: TOhsHostEvent): Integer;
var
  lSink: IOhsEventSink;
begin
  Result:=0;
  if FHost=nil then
    Exit;
  lSink:=TOhsEventSink.Create(aHandler);
  Result:=FHost.Subscribe(POhsChar(UTF8String(aEvent)),lSink);
  if Result<>0 then
  begin
    SetLength(FSubscriptions,Length(FSubscriptions)+1);
    FSubscriptions[High(FSubscriptions)]:=Result;
  end;
end;

function TOhsPlugin.HasLocation(const aLocation: string): Boolean;
begin
  Result:=(FHost<>nil) and FHost.UI.HasLocation(POhsChar(UTF8String(aLocation)));
end;

procedure TOhsPlugin.ShowMessage(const aText: string; aKind: Integer);
begin
  if FHost<>nil then
    FHost.ShowMessage(aKind,POhsChar(UTF8String(aText)));
end;

procedure TOhsPlugin.Log(const aText: string);
begin
  if FHost<>nil then
    FHost.Log(POhsChar(UTF8String(aText)));
end;

function TOhsPlugin.Data: IOhsDataAccess;
begin
  Result:=nil;
  if FHost<>nil then
    Supports(FHost,IOhsDataAccess,Result);
end;

function TOhsPlugin.Fields: IOhsFields;
begin
  Result:=nil;
  if FHost<>nil then
    Supports(FHost,IOhsFields,Result);
end;

function TOhsPlugin.OpenRecords(const aName: string; const aFilter: array of string): IOhsRecords;
var
  lData: IOhsDataAccess;
  lFilter: TOhsContext;
  lIntf: IOhsContext;
  i: Integer;
begin
  Result:=nil;
  lData:=Data;
  if lData=nil then
    Exit;
  lFilter:=TOhsContext.Create;
  lIntf:=lFilter;
  i:=0;
  while i<High(aFilter) do
  begin
    lFilter.SetValue(aFilter[i],aFilter[i+1]);
    Inc(i,2);
  end;
  Result:=lData.OpenRecords(POhsChar(UTF8String(aName)),lIntf);
end;

function TOhsPlugin.DataVersion: Integer;
var
  lData: IOhsDataAccess;
begin
  lData:=Data;
  if lData=nil then
    Result:=0
  else
    Result:=lData.GetDataVersion;
end;

function TOhsPlugin.AddField(const aRecordSet, aKey, aTitle: string; aKind, aWidth: Integer;
  aText: TOhsFieldTextEvent; aNumber: TOhsFieldNumberEvent; aTotal: TOhsFieldTotalEvent): Integer;
var
  lFields: IOhsFields;
  lProvider: IOhsFieldProvider;
begin
  Result:=0;
  lFields:=Fields;
  if lFields=nil then
    Exit;
  // Held here, so a provider the host refuses is freed again: a const parameter counts no reference.
  lProvider:=TOhsFieldProvider.Create(aText,aNumber,aTotal);
  Result:=lFields.AddField(POhsChar(UTF8String(aRecordSet)),POhsChar(UTF8String(aKey)),
    POhsChar(UTF8String(aTitle)),aKind,aWidth,lProvider);
  if Result<>0 then
  begin
    SetLength(FFields,Length(FFields)+1);
    FFields[High(FFields)]:=Result;
  end;
end;

procedure TOhsPlugin.FieldsChanged;
var
  lFields: IOhsFields;
begin
  lFields:=Fields;
  if lFields<>nil then
    lFields.FieldsChanged;
end;

function TOhsPlugin.AddSeries(const aLocation, aTitle: string; aHandler: TOhsSeriesEvent): Integer;
var
  lSeries: IOhsSeries;
  lProvider: IOhsSeriesProvider;
begin
  Result:=0;
  if (FHost=nil) or not Supports(FHost,IOhsSeries,lSeries) then
    Exit;
  // Held here, so one the host refuses is freed again: a const parameter counts no reference.
  lProvider:=TOhsSeriesProvider.Create(aHandler);
  Result:=lSeries.AddSeries(POhsChar(UTF8String(aLocation)),POhsChar(UTF8String(aTitle)),lProvider);
end;

procedure TOhsPlugin.ShowSeries(aHandle: Integer; aShow: Boolean);
var
  lSeries: IOhsSeries;
begin
  if (FHost<>nil) and (aHandle<>0) and Supports(FHost,IOhsSeries,lSeries) then
    lSeries.ShowSeries(aHandle,aShow);
end;

procedure TOhsPlugin.SeriesChanged(aHandle: Integer);
var
  lSeries: IOhsSeries;
begin
  if (FHost<>nil) and (aHandle<>0) and Supports(FHost,IOhsSeries,lSeries) then
    lSeries.SeriesChanged(aHandle);
end;

function TOhsPlugin.Preference(const aKey: string): string;
var
  lPreferences: IOhsPreferences;
begin
  Result:='';
  lPreferences:=nil;
  if (FHost<>nil) and Supports(FHost,IOhsPreferences,lPreferences) then
    Result:=OhsStr(lPreferences.GetPreference(POhsChar(UTF8String(aKey))));
end;

function TOhsPlugin.SetPreference(const aKey, aJson: string): Boolean;
var
  lPreferences: IOhsPreferences;
begin
  lPreferences:=nil;
  Result:=(FHost<>nil) and Supports(FHost,IOhsPreferences,lPreferences)
    and lPreferences.SetPreference(POhsChar(UTF8String(aKey)),POhsChar(UTF8String(aJson)));
end;

function TOhsPlugin.HostInfo(const aKey: string): string;
begin
  Result:='';
  if FHost<>nil then
    Result:=OhsStr(FHost.GetInfo(POhsChar(UTF8String(aKey))));
end;

function TOhsPlugin.ApiLevel: Integer;
begin
  Result:=StrToIntDef(HostInfo(OHS_HOST_APILEVEL),1);
  if Result<1 then
    Result:=1;
end;

function TOhsPlugin.Batch: Boolean;
begin
  Result:=SameText(HostInfo(OHS_HOST_BATCH),'true');
end;

function TOhsPlugin.Option(const aKey: string): string;
begin
  Result:=HostInfo(OHS_HOST_OPTION+aKey);
end;

function TOhsPlugin.StartTimer(aIntervalMs: Integer; aHandler: TOhsTimerEvent): Integer;
var
  lTimers: IOhsTimers;
  lSink: IOhsTimerSink;
begin
  Result:=0;
  lTimers:=nil;
  if (FHost=nil) or not Supports(FHost,IOhsTimers,lTimers) then
    Exit;
  lSink:=TOhsTimerSink.Create(aHandler);
  Result:=lTimers.StartTimer(aIntervalMs,lSink);
  if Result<>0 then
  begin
    SetLength(FTimers,Length(FTimers)+1);
    FTimers[High(FTimers)]:=Result;
  end;
end;

procedure TOhsPlugin.StopTimer(aHandle: Integer);
var
  lTimers: IOhsTimers;
  i: Integer;
begin
  for i:=High(FTimers) downto 0 do
    if FTimers[i]=aHandle then
      Delete(FTimers,i,1);
  lTimers:=nil;
  if (aHandle<>0) and (FHost<>nil) and Supports(FHost,IOhsTimers,lTimers) then
    lTimers.StopTimer(aHandle);
end;

function TOhsPlugin.CanPrint: Boolean;
var
  lPrint: IOhsPrint;
begin
  lPrint:=nil;
  Result:=(FHost<>nil) and Supports(FHost,IOhsPrint,lPrint);
end;

function TOhsPlugin.PrintPreview(const aTitle: string; const aSource: IOhsPrintSource): Boolean;
var
  lPrint: IOhsPrint;
begin
  lPrint:=nil;
  Result:=(FHost<>nil) and Supports(FHost,IOhsPrint,lPrint);
  if Result then
    lPrint.Preview(POhsChar(UTF8String(aTitle)),aSource);
end;

function TOhsPlugin.ExportPdf(const aTitle: string; const aSource: IOhsPrintSource; const aFileName: string): string;
var
  lPrint: IOhsPrint;
begin
  lPrint:=nil;
  if (FHost=nil) or not Supports(FHost,IOhsPrint,lPrint) then
    Exit('the host cannot print');
  Result:=OhsStr(lPrint.ExportPdf(POhsChar(UTF8String(aTitle)),aSource,POhsChar(UTF8String(aFileName))));
end;

function TOhsPlugin.PutClipboard(const aData: IOhsClipboardData): string;
var
  lClipboard: IOhsClipboard;
begin
  lClipboard:=nil;
  if (FHost=nil) or not Supports(FHost,IOhsClipboard,lClipboard) then
    Exit('the host has no clipboard');
  Result:=OhsStr(lClipboard.PutClipboard(aData));
end;

function TOhsPlugin.ExportPicture(const aSource: IOhsPrintSource; aPage: Integer; const aFormat, aFileName: string;
  aDpi: Integer; aTransparent: Boolean): string;
var
  lPictures: IOhsPagePictures;
begin
  lPictures:=nil;
  if (FHost=nil) or not Supports(FHost,IOhsPagePictures,lPictures) then
    Exit('the host makes no pictures of pages');
  Result:=OhsStr(lPictures.ExportPicture(aSource,aPage,POhsChar(UTF8String(aFormat)),aDpi,aTransparent,
    POhsChar(UTF8String(aFileName))));
end;

function TOhsPlugin.CopyPage(const aSource: IOhsPrintSource; aPage: Integer): string;
var
  lPictures: IOhsPagePictures;
begin
  lPictures:=nil;
  if (FHost=nil) or not Supports(FHost,IOhsPagePictures,lPictures) then
    Exit('the host makes no pictures of pages');
  Result:=OhsStr(lPictures.CopyPage(aSource,aPage));
end;

function TOhsPlugin.ReportProblem(const aWhat, aWhere, aWhy, aFix: string): Boolean;
var
  lReport: IOhsBatchReport;
begin
  lReport:=nil;
  Result:=(FHost<>nil) and Supports(FHost,IOhsBatchReport,lReport);
  if Result then
    lReport.Problem(POhsChar(UTF8String(aWhat)),POhsChar(UTF8String(aWhere)),POhsChar(UTF8String(aWhy)),
      POhsChar(UTF8String(aFix)));
end;

function OhsCanvasOf(const aControl: IOhsControl): IOhsCanvas;
begin
  Result:=nil;
  if aControl<>nil then
    Supports(aControl,IOhsCanvas,Result);
end;

function OhsSetPanelGlyph(const aTarget: IUnknown; const aFileName: string): Boolean;
var
  lLook: IOhsControlLook;
  lData: TOhsBytes;
begin
  Result:=False;
  try
    if (aTarget=nil) or not FileExists(aFileName) or not Supports(aTarget,IOhsControlLook,lLook) then
      Exit;
    lData:=OhsLoadFileBytes(aFileName);
    if Length(lData)=0 then
      Exit;
    lLook.SetGlyph(@lData[0],Length(lData),OHS_GLYPH_PNG);
    Result:=True;
  except
    OhsReportException('OhsSetPanelGlyph');
  end;
end;

{ TOhsScenePages }

constructor TOhsScenePages.Create(aOnCount: TOhsPageCountEvent; aOnPage: TOhsPageEvent; aOnSize: TOhsPageSizeEvent);
begin
  inherited Create(aOnCount,aOnPage);
  FOnSize:=aOnSize;
end;

function TOhsScenePages.PageSize(aIndex: Integer; out aWidthMm, aHeightMm: Double): LongBool; stdcall;
begin
  aWidthMm:=0;
  aHeightMm:=0;
  try
    if Assigned(FOnSize) then
      FOnSize(aIndex,aWidthMm,aHeightMm);
  except
    aWidthMm:=0;
  end;
  Result:=(aWidthMm>0) and (aHeightMm>0);
end;

{ TOhsClipboardData }

procedure TOhsClipboardData.Add(const aFormat: string; const aData: array of Byte);
begin
  SetLength(FFormats,Length(FFormats)+1);
  SetLength(FData,Length(FFormats));
  FFormats[High(FFormats)]:=aFormat;
  FData[High(FData)]:=OhsBytesOf(aData);
end;

procedure TOhsClipboardData.AddText(const aFormat, aText: string);
var
  lText: UTF8String;
  lBytes: TOhsBytes;
begin
  lText:=UTF8String(aText);
  lBytes:=nil;
  SetLength(lBytes,Length(lText));
  if lText<>'' then
    Move(lText[1],lBytes[0],Length(lText));
  Add(aFormat,lBytes);
end;

function TOhsClipboardData.GetFormatCount: Integer; stdcall;
begin
  Result:=Length(FFormats);
end;

function TOhsClipboardData.GetFormat(aIndex: Integer): POhsChar; stdcall;
begin
  if (aIndex<0) or (aIndex>High(FFormats)) then
    Result:=nil
  else
    Result:=POhsChar(FFormats[aIndex]);
end;

function TOhsClipboardData.GetData(aIndex: Integer; out aData: Pointer; out aSize: Integer): LongBool; stdcall;
begin
  aData:=nil;
  aSize:=0;
  Result:=(aIndex>=0) and (aIndex<=High(FData)) and (FData[aIndex]<>nil);
  if Result then
  begin
    aData:=@FData[aIndex][0];
    aSize:=Length(FData[aIndex]);
  end;
end;

{ TOhsPrintPages }

constructor TOhsPrintPages.Create(aOnCount: TOhsPageCountEvent; aOnPage: TOhsPageEvent);
begin
  inherited Create;
  FOnCount:=aOnCount;
  FOnPage:=aOnPage;
end;

function TOhsPrintPages.PageCount(aWidthMm, aHeightMm: Double): Integer; stdcall;
begin
  Result:=0;
  try
    if Assigned(FOnCount) then
      Result:=FOnCount(aWidthMm,aHeightMm);
  except
    Result:=0;
  end;
end;

function TOhsPrintPages.Page(aIndex: Integer; aWidthMm, aHeightMm: Double): POhsChar; stdcall;
begin
  FValue:='';
  try
    if Assigned(FOnPage) then
      FValue:=UTF8String(FOnPage(aIndex,aWidthMm,aHeightMm));
  except
    FValue:='';
  end;
  Result:=POhsChar(FValue);
end;

function TOhsPlugin.FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
var
  lDialogs: IOhsDialogs;
begin
  Result:='';
  lDialogs:=nil;
  if (FHost<>nil) and Supports(FHost,IOhsDialogs,lDialogs) then
    Result:=OhsStr(lDialogs.FileDialog(aSave,POhsChar(UTF8String(aTitle)),POhsChar(UTF8String(aFilter)),
      POhsChar(UTF8String(aFileName))));
end;

function TOhsPlugin.Store: IOhsStore;
begin
  Result:=nil;
  if FHost<>nil then
    Supports(FHost,IOhsStore,Result);
end;

function TOhsPlugin.StoredValue(const aKey: string): string;
var
  lStore: IOhsStore;
begin
  lStore:=Store;
  if lStore=nil then
    Result:=''
  else
    Result:=OhsStr(lStore.GetValue(POhsChar(UTF8String(aKey))));
end;

function TOhsPlugin.StoreValue(const aKey, aJson: string): Boolean;
var
  lStore: IOhsStore;
begin
  lStore:=Store;
  Result:=(lStore<>nil) and lStore.SetValue(POhsChar(UTF8String(aKey)),POhsChar(UTF8String(aJson)));
end;

function TOhsPlugin.WriteRecords(const aRecordSet, aChange: string): string;
var
  lWrite: IOhsDataWrite;
begin
  lWrite:=nil;
  if FHost<>nil then
    Supports(FHost,IOhsDataWrite,lWrite);
  if lWrite=nil then
    Result:='the host takes no changes'
  else
    Result:=OhsStr(lWrite.WriteRecords(POhsChar(UTF8String(aRecordSet)),POhsChar(UTF8String(aChange))));
end;

function TOhsPlugin.SetKeyOptions(const aKey: string; aOptions: Integer): Boolean;
var
  lWrite: IOhsDataWrite;
begin
  lWrite:=nil;
  if FHost<>nil then
    Supports(FHost,IOhsDataWrite,lWrite);
  Result:=(lWrite<>nil) and lWrite.SetKeyOptions(POhsChar(UTF8String(aKey)),aOptions);
end;

function TOhsPlugin.GetInfo(aKey: POhsChar): POhsChar; stdcall;
begin
  FInfoValue:=FInfo.Values[OhsStr(aKey)];
  Result:=POhsChar(FInfoValue);
end;

function TOhsPlugin.Initialize(const aHost: IOhsHost): LongBool; stdcall;
begin
  FHost:=aHost;
  GOhsPlugin:=Self;
  try
    DoInitialize;
    Result:=True;
  except
    on E: Exception do
    begin
      OhsReportException('initialize');
      Log('Initialize failed: '+E.Message);
      SetInfo(OHS_INFO_ERROR,E.Message);
      Result:=False;
    end;
  end;
end;

procedure TOhsPlugin.Finalize; stdcall;
var
  i: Integer;
begin
  try
    DoFinalize;
  except
    OhsReportException('finalize');
  end;
  if FHost<>nil then
    for i:=0 to High(FSubscriptions) do
      FHost.Unsubscribe(FSubscriptions[i]);
  FSubscriptions:=nil;
  for i:=High(FTimers) downto 0 do
    StopTimer(FTimers[i]);
  FTimers:=nil;
  if FHost<>nil then
    for i:=0 to High(FFields) do
      if Fields<>nil then
        Fields.RemoveField(FFields[i]);
  FFields:=nil;
  for i:=0 to FCommandObjects.Count-1 do
    TOhsCommand(FCommandObjects[i]).UI:=nil;
  FCommandObjects.Clear;
  FCommands.Clear;
  FHost:=nil;
end;


initialization

finalization
  FreeAndNil(GReported);

end.
