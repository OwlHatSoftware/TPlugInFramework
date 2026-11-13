{ ohsPluginFramework - the host side of data and fields.

  TOhsRecords is a record set as the host hands it out: a copy of its data, built
  with AddRecord and the Put methods. TOhsDataRegistry keeps the record sets a host
  lends (each a method that builds one) and the fields plugins added. It knows no
  host types: the host registers its record sets and listens to OnFieldsChanged to
  show the fields with its own.

  TOhsUIRegistry owns one (its Data property), and each plugin's TOhsPluginSite
  answers IOhsDataAccess and IOhsFields through it. }
unit ohs.plugin.data;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
  {$INTERFACES COM}
{$ENDIF}

interface

uses
  Classes, SysUtils, ohs.plugin.api, ohs.plugin.helpers;

type
  { A record set to hand out. Make it with its fields, then for each record
    AddRecord and Put its values; a value not put is '' and 0. }
  TOhsRecords = class(TInterfacedObject, IOhsRecords)
  private
    FName: string;
    FFields: array of string;
    FKinds: array of Integer;
    FTexts: array of array of string;
    FNumbers: array of array of Double;
    FRecordNumbers: array of Integer;
    FCount: Integer;
    function ValidCell(aRecord, aField: Integer): Boolean;
  public
    constructor Create(const aName: string; const aFields: array of string;
      const aKinds: array of Integer);
    // Starts a record; aNumber is its place in the whole record set (-1 for none)
    procedure AddRecord(aNumber: Integer = -1);
    // Values of the last record added; aField by index or name
    procedure Put(aField: Integer; const aText: string); overload;
    procedure Put(const aField, aText: string); overload;
    procedure PutNumber(aField: Integer; aValue: Double); overload;
    procedure PutNumber(const aField: string; aValue: Double); overload;
    // 0 for none, which leaves the text ''
    procedure PutDate(aField: Integer; aValue: Double); overload;
    procedure PutDate(const aField: string; aValue: Double); overload;
    procedure PutBoolean(aField: Integer; aValue: Boolean); overload;
    procedure PutBoolean(const aField: string; aValue: Boolean); overload;
    // Keeps the records whose field of each key of aFilter has its text
    procedure ApplyFilter(const aFilter: IOhsContext);
    function Text(aRecord: Integer; const aField: string): string;
    function Number(aRecord: Integer; const aField: string): Double;
    // IOhsRecords
    function GetName: POhsChar; stdcall;
    function GetRecordCount: Integer; stdcall;
    function GetFieldCount: Integer; stdcall;
    function GetFieldName(aField: Integer): POhsChar; stdcall;
    function GetFieldKind(aField: Integer): Integer; stdcall;
    function FieldIndex(aName: POhsChar): Integer; stdcall;
    function GetText(aRecord, aField: Integer): POhsChar; stdcall;
    function GetNumber(aRecord, aField: Integer): Double; stdcall;
    function GetRecordNumber(aRecord: Integer): Integer; stdcall;
    function IndexOf(const aField: string): Integer;
    property Count: Integer read FCount;
  end;

  // Builds a record set; aFilter as the plugin passed it (may be nil). The
  // registry applies the field filters afterwards, so the method only needs to
  // read the parameters it takes, or use the filter to build less.
  TOhsRecordSource = function(const aFilter: IOhsContext): TOhsRecords of object;

  { A field a plugin added. }
  TOhsField = class
  private
    FHandle: Integer;
    FOwner: TObject;
    FRecordSet: string;
    FKey: string;
    FTitle: string;
    FKind: Integer;
    FWidth: Integer;
    FProvider: IOhsFieldProvider;
  public
    // Guarded calls of the provider: '' and False when it fails
    function Text(aRecord, aDecimals: Integer): string;
    function Number(aRecord: Integer; out aValue: Double): Boolean;
    function TotalText(aValue: Double): string;
    property Handle: Integer read FHandle;
    property Owner: TObject read FOwner;
    property RecordSet: string read FRecordSet;
    property Key: string read FKey;
    property Title: string read FTitle;
    property Kind: Integer read FKind;
    property Width: Integer read FWidth;
  end;

  // '' to take the field, or why not
  TOhsFieldCheckEvent = function(const aRecordSet, aKey: string): string of object;
  TOhsDataLogEvent = procedure(const aText: string) of object;
  // The JSON text of aKey in the document, '' for none
  TOhsStoreGetEvent = function(const aKey: string): string of object;
  // Sets aKey to aJson ('' removes it); '' when done, or why not
  TOhsStoreSetEvent = function(const aKey, aJson: string): string of object;
  // Changes records of aRecordSet as aChange (JSON) says; '' when done, or why not
  TOhsWriteEvent = function(const aRecordSet, aChange: string): string of object;
  // Sets OHS_KEY_* options of a key of the store; '' when done, or why not
  TOhsKeyOptionsEvent = function(const aKey: string; aOptions: Integer): string of object;

  TOhsDataRegistry = class
  private
    FSources: TStringList;
    FFields: TList;
    FVersion: Integer;
    FNextHandle: Integer;
    FOnFieldsChanged: TNotifyEvent;
    FOnValuesChanged: TNotifyEvent;
    FOnCheckField: TOhsFieldCheckEvent;
    FOnLog: TOhsDataLogEvent;
    FOnGetValue: TOhsStoreGetEvent;
    FOnSetValue: TOhsStoreSetEvent;
    FOnWrite: TOhsWriteEvent;
    FOnKeyOptions: TOhsKeyOptionsEvent;
    function GetFieldCount: Integer;
    function GetField(aIndex: Integer): TOhsField;
    procedure Log(const aText: string);
  public
    constructor Create;
    destructor Destroy; override;
    procedure RegisterRecords(const aName: string; aSource: TOhsRecordSource);
    procedure UnregisterRecords(const aName: string);
    function RecordSetNames: string;
    // nil for an unknown name or when the source fails
    function OpenRecords(const aName: string; const aFilter: IOhsContext): IOhsRecords;
    // Call when the data changed: raises the version, and tells about the values
    procedure DataChanged;
    function AddField(aOwner: TObject; const aRecordSet, aKey, aTitle: string; aKind, aWidth: Integer;
      const aProvider: IOhsFieldProvider): Integer;
    // aOwner nil removes whatever the handle is
    procedure RemoveField(aHandle: Integer; aOwner: TObject = nil);
    procedure RemoveOwner(aOwner: TObject);
    // The field of aKey (ignoring case) on aRecordSet; nil for none
    function FindField(const aRecordSet, aKey: string): TOhsField;
    procedure FieldsChanged;
    // The store of the document: '' and False without OnGetValue and OnSetValue
    function StoredValue(const aKey: string): string;
    function StoreValue(const aKey, aJson: string): Boolean;
    // Changes of records: '' when done, otherwise why not (also when the host takes none)
    function WriteRecords(const aRecordSet, aChange: string): string;
    function SetKeyOptions(const aKey: string; aOptions: Integer): Boolean;
    property Version: Integer read FVersion;
    property FieldCount: Integer read GetFieldCount;
    property Fields[aIndex: Integer]: TOhsField read GetField;
    // Fields were added or removed
    property OnFieldsChanged: TNotifyEvent read FOnFieldsChanged write FOnFieldsChanged;
    // The values of fields changed: by a plugin, or by DataChanged
    property OnValuesChanged: TNotifyEvent read FOnValuesChanged write FOnValuesChanged;
    property OnCheckField: TOhsFieldCheckEvent read FOnCheckField write FOnCheckField;
    property OnLog: TOhsDataLogEvent read FOnLog write FOnLog;
    property OnGetValue: TOhsStoreGetEvent read FOnGetValue write FOnGetValue;
    property OnSetValue: TOhsStoreSetEvent read FOnSetValue write FOnSetValue;
    property OnWrite: TOhsWriteEvent read FOnWrite write FOnWrite;
    property OnKeyOptions: TOhsKeyOptionsEvent read FOnKeyOptions write FOnKeyOptions;
  end;

// A number as record sets write it: a point for decimals, no thousands
function OhsNumberText(aValue: Double): string;
// A date as record sets write it, yyyy-mm-dd; '' for 0
function OhsDateText(aValue: Double): string;
// Reads yyyy-mm-dd (or a number of days); False when it is neither
function OhsTryDate(const aText: string; out aValue: Double): Boolean;

{ The text of a series (IOhsSeriesProvider.GetSeries): a plugin builds it with
  OhsSeriesLine, the host reads it with OhsParseSeries. }
type
  TOhsSeriesPeriod = record
    StartDate, EndDate: TDateTime;   // the end not included
    Amount, Total: Double;           // the amount of the period, and the running total to its end
    Text: string;                    // written over its bar; may be empty
  end;
  TOhsSeriesPeriods = array of TOhsSeriesPeriod;

// One line of a period, with its #10
function OhsSeriesLine(aStart, aEnd: TDateTime; aAmount, aTotal: Double; const aText: string = ''): string;
// Lines that cannot be read are left out
procedure OhsParseSeries(const aText: string; out aSubtitle: string; out aPeriods: TOhsSeriesPeriods);

implementation

type
  TOhsSourceHolder = class
    Source: TOhsRecordSource;
  end;

function OhsNumberText(aValue: Double): string;
var
  lFormat: TFormatSettings;
begin
  lFormat:=DefaultFormatSettings;
  lFormat.DecimalSeparator:='.';
  lFormat.ThousandSeparator:=#0;
  Result:=FloatToStrF(aValue,ffGeneral,15,0,lFormat);
end;

function OhsDateText(aValue: Double): string;
begin
  if aValue=0 then
    Result:=''
  else
    Result:=FormatDateTime('yyyy"-"mm"-"dd',aValue);
end;

function OhsTryDate(const aText: string; out aValue: Double): Boolean;
var
  y, m, d: Integer;
  lDate: TDateTime;
  lFormat: TFormatSettings;
begin
  aValue:=0;
  Result:=False;
  if (Length(aText)=10) and (aText[5]='-') and (aText[8]='-')
    and TryStrToInt(Copy(aText,1,4),y) and TryStrToInt(Copy(aText,6,2),m)
    and TryStrToInt(Copy(aText,9,2),d) and TryEncodeDate(y,m,d,lDate) then
  begin
    aValue:=lDate;
    Exit(True);
  end;
  lFormat:=DefaultFormatSettings;
  lFormat.DecimalSeparator:='.';
  Result:=TryStrToFloat(aText,aValue,lFormat);
end;

function OhsSeriesLine(aStart, aEnd: TDateTime; aAmount, aTotal: Double; const aText: string): string;
begin
  Result:=OhsDateText(aStart)+#9+OhsDateText(aEnd)+#9+OhsNumberText(aAmount)+#9+OhsNumberText(aTotal);
  if aText<>'' then
    Result:=Result+#9+StringReplace(StringReplace(aText,#9,' ',[rfReplaceAll]),#10,' ',[rfReplaceAll]);
  Result:=Result+#10;
end;

procedure OhsParseSeries(const aText: string; out aSubtitle: string; out aPeriods: TOhsSeriesPeriods);
var
  lLines, lCells: TStringList;
  lPeriod: TOhsSeriesPeriod;
  lStart, lEnd, lAmount, lTotal: Double;
  i, n: Integer;
begin
  aSubtitle:='';
  aPeriods:=nil;
  lLines:=TStringList.Create;
  lCells:=TStringList.Create;
  try
    lLines.LineBreak:=#10;
    lCells.LineBreak:=#10;
    lLines.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
    if lLines.Count>0 then
      aSubtitle:=lLines[0];
    n:=0;
    SetLength(aPeriods,lLines.Count);
    for i:=1 to lLines.Count-1 do
    begin
      lCells.Text:=StringReplace(lLines[i],#9,#10,[rfReplaceAll]);
      if (lCells.Count<4) or not OhsTryDate(lCells[0],lStart) or not OhsTryDate(lCells[1],lEnd)
        or not OhsTryDate(lCells[2],lAmount) or not OhsTryDate(lCells[3],lTotal) then
        Continue;
      lPeriod:=Default(TOhsSeriesPeriod);
      lPeriod.StartDate:=lStart;
      lPeriod.EndDate:=lEnd;
      lPeriod.Amount:=lAmount;
      lPeriod.Total:=lTotal;
      if lCells.Count>4 then
        lPeriod.Text:=lCells[4];
      aPeriods[n]:=lPeriod;
      Inc(n);
    end;
    SetLength(aPeriods,n);
  finally
    lCells.Free;
    lLines.Free;
  end;
end;

{ TOhsRecords }

constructor TOhsRecords.Create(const aName: string; const aFields: array of string;
  const aKinds: array of Integer);
var
  i: Integer;
begin
  inherited Create;
  FName:=aName;
  SetLength(FFields,Length(aFields));
  SetLength(FKinds,Length(aFields));
  for i:=0 to High(aFields) do
  begin
    FFields[i]:=aFields[i];
    if i<=High(aKinds) then
      FKinds[i]:=aKinds[i]
    else
      FKinds[i]:=OHS_VALUE_TEXT;
  end;
end;

function TOhsRecords.IndexOf(const aField: string): Integer;
begin
  for Result:=0 to High(FFields) do
    if SameText(FFields[Result],aField) then
      Exit;
  Result:=-1;
end;

function TOhsRecords.ValidCell(aRecord, aField: Integer): Boolean;
begin
  Result:=(aRecord>=0) and (aRecord<FCount) and (aField>=0) and (aField<=High(FFields));
end;

procedure TOhsRecords.AddRecord(aNumber: Integer);
begin
  if FCount>High(FTexts) then
  begin
    SetLength(FTexts,FCount*2+16);
    SetLength(FNumbers,FCount*2+16);
    SetLength(FRecordNumbers,FCount*2+16);
  end;
  SetLength(FTexts[FCount],Length(FFields));
  SetLength(FNumbers[FCount],Length(FFields));
  FRecordNumbers[FCount]:=aNumber;
  Inc(FCount);
end;

procedure TOhsRecords.Put(aField: Integer; const aText: string);
begin
  if ValidCell(FCount-1,aField) then
    FTexts[FCount-1][aField]:=aText;
end;

procedure TOhsRecords.Put(const aField, aText: string);
begin
  Put(IndexOf(aField),aText);
end;

procedure TOhsRecords.PutNumber(aField: Integer; aValue: Double);
begin
  if not ValidCell(FCount-1,aField) then
    Exit;
  FNumbers[FCount-1][aField]:=aValue;
  FTexts[FCount-1][aField]:=OhsNumberText(aValue);
end;

procedure TOhsRecords.PutNumber(const aField: string; aValue: Double);
begin
  PutNumber(IndexOf(aField),aValue);
end;

procedure TOhsRecords.PutDate(aField: Integer; aValue: Double);
begin
  if not ValidCell(FCount-1,aField) then
    Exit;
  FNumbers[FCount-1][aField]:=aValue;
  FTexts[FCount-1][aField]:=OhsDateText(aValue);
end;

procedure TOhsRecords.PutDate(const aField: string; aValue: Double);
begin
  PutDate(IndexOf(aField),aValue);
end;

procedure TOhsRecords.PutBoolean(aField: Integer; aValue: Boolean);
begin
  if not ValidCell(FCount-1,aField) then
    Exit;
  if aValue then
  begin
    FNumbers[FCount-1][aField]:=1;
    FTexts[FCount-1][aField]:='true';
  end
  else
  begin
    FNumbers[FCount-1][aField]:=0;
    FTexts[FCount-1][aField]:='false';
  end;
end;

procedure TOhsRecords.PutBoolean(const aField: string; aValue: Boolean);
begin
  PutBoolean(IndexOf(aField),aValue);
end;

procedure TOhsRecords.ApplyFilter(const aFilter: IOhsContext);
var
  lFields: array of Integer;
  lValues: array of string;
  i, f, lKept: Integer;
  lKey: string;
  lKeep: Boolean;
begin
  if aFilter=nil then
    Exit;
  lFields:=nil;
  lValues:=nil;
  for i:=0 to aFilter.GetCount-1 do
  begin
    lKey:=OhsStr(aFilter.GetKey(i));
    f:=IndexOf(lKey);
    if f<0 then
      Continue;
    SetLength(lFields,Length(lFields)+1);
    lFields[High(lFields)]:=f;
    SetLength(lValues,Length(lValues)+1);
    lValues[High(lValues)]:=OhsContextValue(aFilter,lKey);
  end;
  if lFields=nil then
    Exit;
  lKept:=0;
  for i:=0 to FCount-1 do
  begin
    lKeep:=True;
    for f:=0 to High(lFields) do
      if not SameText(FTexts[i][lFields[f]],lValues[f]) then
      begin
        lKeep:=False;
        Break;
      end;
    if not lKeep then
      Continue;
    if lKept<>i then
    begin
      FTexts[lKept]:=FTexts[i];
      FNumbers[lKept]:=FNumbers[i];
      FRecordNumbers[lKept]:=FRecordNumbers[i];
    end;
    Inc(lKept);
  end;
  FCount:=lKept;
end;

function TOhsRecords.Text(aRecord: Integer; const aField: string): string;
var
  f: Integer;
begin
  f:=IndexOf(aField);
  if ValidCell(aRecord,f) then
    Result:=FTexts[aRecord][f]
  else
    Result:='';
end;

function TOhsRecords.Number(aRecord: Integer; const aField: string): Double;
var
  f: Integer;
begin
  f:=IndexOf(aField);
  if ValidCell(aRecord,f) then
    Result:=FNumbers[aRecord][f]
  else
    Result:=0;
end;

function TOhsRecords.GetName: POhsChar; stdcall;
begin
  Result:=POhsChar(FName);
end;

function TOhsRecords.GetRecordCount: Integer; stdcall;
begin
  Result:=FCount;
end;

function TOhsRecords.GetFieldCount: Integer; stdcall;
begin
  Result:=Length(FFields);
end;

function TOhsRecords.GetFieldName(aField: Integer): POhsChar; stdcall;
begin
  if (aField>=0) and (aField<=High(FFields)) then
    Result:=POhsChar(FFields[aField])
  else
    Result:='';
end;

function TOhsRecords.GetFieldKind(aField: Integer): Integer; stdcall;
begin
  if (aField>=0) and (aField<=High(FKinds)) then
    Result:=FKinds[aField]
  else
    Result:=OHS_VALUE_TEXT;
end;

function TOhsRecords.FieldIndex(aName: POhsChar): Integer; stdcall;
begin
  try
    Result:=IndexOf(OhsStr(aName));
  except
    Result:=-1;
  end;
end;

function TOhsRecords.GetText(aRecord, aField: Integer): POhsChar; stdcall;
begin
  if ValidCell(aRecord,aField) then
    Result:=POhsChar(FTexts[aRecord][aField])
  else
    Result:='';
end;

function TOhsRecords.GetNumber(aRecord, aField: Integer): Double; stdcall;
begin
  if ValidCell(aRecord,aField) then
    Result:=FNumbers[aRecord][aField]
  else
    Result:=0;
end;

function TOhsRecords.GetRecordNumber(aRecord: Integer): Integer; stdcall;
begin
  if (aRecord>=0) and (aRecord<FCount) then
    Result:=FRecordNumbers[aRecord]
  else
    Result:=-1;
end;

{ TOhsField }

function TOhsField.Text(aRecord, aDecimals: Integer): string;
begin
  Result:='';
  if FProvider<>nil then
    try
      Result:=OhsStr(FProvider.GetFieldText(POhsChar(UTF8String(FKey)),aRecord,aDecimals));
    except
      Result:='';
    end;
end;

function TOhsField.Number(aRecord: Integer; out aValue: Double): Boolean;
begin
  aValue:=0;
  Result:=False;
  if FProvider<>nil then
    try
      Result:=FProvider.GetFieldNumber(POhsChar(UTF8String(FKey)),aRecord,aValue);
    except
      aValue:=0;
      Result:=False;
    end;
end;

function TOhsField.TotalText(aValue: Double): string;
begin
  Result:='';
  if FProvider<>nil then
    try
      Result:=OhsStr(FProvider.GetTotalText(POhsChar(UTF8String(FKey)),aValue));
    except
      Result:='';
    end;
end;

{ TOhsDataRegistry }

constructor TOhsDataRegistry.Create;
begin
  inherited Create;
  FSources:=TStringList.Create;
  FSources.OwnsObjects:=True;
  FSources.CaseSensitive:=False;
  FFields:=TList.Create;
end;

destructor TOhsDataRegistry.Destroy;
var
  i: Integer;
begin
  FOnFieldsChanged:=nil;
  FOnValuesChanged:=nil;
  for i:=FFields.Count-1 downto 0 do
    TOhsField(FFields[i]).Free;
  FFields.Free;
  FSources.Free;
  inherited Destroy;
end;

procedure TOhsDataRegistry.Log(const aText: string);
begin
  if Assigned(FOnLog) then
    FOnLog(aText);
end;

function TOhsDataRegistry.GetFieldCount: Integer;
begin
  Result:=FFields.Count;
end;

function TOhsDataRegistry.GetField(aIndex: Integer): TOhsField;
begin
  Result:=TOhsField(FFields[aIndex]);
end;

procedure TOhsDataRegistry.RegisterRecords(const aName: string; aSource: TOhsRecordSource);
var
  lHolder: TOhsSourceHolder;
begin
  UnregisterRecords(aName);
  lHolder:=TOhsSourceHolder.Create;
  lHolder.Source:=aSource;
  FSources.AddObject(aName,lHolder);
end;

procedure TOhsDataRegistry.UnregisterRecords(const aName: string);
var
  i: Integer;
begin
  i:=FSources.IndexOf(aName);
  if i>=0 then
    FSources.Delete(i);
end;

function TOhsDataRegistry.RecordSetNames: string;
var
  i: Integer;
begin
  Result:='';
  for i:=0 to FSources.Count-1 do
  begin
    if i>0 then
      Result:=Result+#10;
    Result:=Result+FSources[i];
  end;
end;

function TOhsDataRegistry.OpenRecords(const aName: string; const aFilter: IOhsContext): IOhsRecords;
var
  i: Integer;
  lRecords: TOhsRecords;
begin
  Result:=nil;
  i:=FSources.IndexOf(aName);
  if i<0 then
    Exit;
  try
    lRecords:=TOhsSourceHolder(FSources.Objects[i]).Source(aFilter);
    if lRecords=nil then
      Exit;
    Result:=lRecords;
    lRecords.ApplyFilter(aFilter);
  except
    on E: Exception do
    begin
      Result:=nil;
      Log(Format('Cannot open %s: %s',[aName,E.Message]));
    end;
  end;
end;

procedure TOhsDataRegistry.DataChanged;
begin
  Inc(FVersion);
  if (FFields.Count>0) and Assigned(FOnValuesChanged) then
    FOnValuesChanged(Self);
end;

function TOhsDataRegistry.FindField(const aRecordSet, aKey: string): TOhsField;
var
  i: Integer;
begin
  for i:=0 to FFields.Count-1 do
  begin
    Result:=TOhsField(FFields[i]);
    if SameText(Result.FRecordSet,aRecordSet) and SameText(Result.FKey,aKey) then
      Exit;
  end;
  Result:=nil;
end;

function TOhsDataRegistry.AddField(aOwner: TObject; const aRecordSet, aKey, aTitle: string;
  aKind, aWidth: Integer; const aProvider: IOhsFieldProvider): Integer;
var
  lField: TOhsField;
  lWhyNot: string;
begin
  Result:=0;
  if (aProvider=nil) or (Trim(aKey)='') or (FSources.IndexOf(aRecordSet)<0) then
  begin
    Log(Format('Field %s refused: no record set %s',[aKey,aRecordSet]));
    Exit;
  end;
  if FindField(aRecordSet,aKey)<>nil then
  begin
    Log(Format('Field %s refused: another plugin has it',[aKey]));
    Exit;
  end;
  if Assigned(FOnCheckField) then
  begin
    lWhyNot:=FOnCheckField(aRecordSet,aKey);
    if lWhyNot<>'' then
    begin
      Log(Format('Field %s refused: %s',[aKey,lWhyNot]));
      Exit;
    end;
  end;
  lField:=TOhsField.Create;
  Inc(FNextHandle);
  lField.FHandle:=FNextHandle;
  lField.FOwner:=aOwner;
  lField.FRecordSet:=aRecordSet;
  lField.FKey:=Trim(aKey);
  lField.FTitle:=aTitle;
  if lField.FTitle='' then
    lField.FTitle:=lField.FKey;
  if (aKind<OHS_VALUE_TEXT) or (aKind>OHS_VALUE_BOOLEAN) then
    aKind:=OHS_VALUE_TEXT;
  lField.FKind:=aKind;
  lField.FWidth:=aWidth;
  lField.FProvider:=aProvider;
  FFields.Add(lField);
  Result:=lField.FHandle;
  if Assigned(FOnFieldsChanged) then
    FOnFieldsChanged(Self);
end;

procedure TOhsDataRegistry.RemoveField(aHandle: Integer; aOwner: TObject);
var
  i: Integer;
  lField: TOhsField;
begin
  for i:=FFields.Count-1 downto 0 do
  begin
    lField:=TOhsField(FFields[i]);
    if (lField.FHandle=aHandle) and ((aOwner=nil) or (lField.FOwner=aOwner)) then
    begin
      FFields.Delete(i);
      lField.Free;
      if Assigned(FOnFieldsChanged) then
        FOnFieldsChanged(Self);
      Exit;
    end;
  end;
end;

procedure TOhsDataRegistry.RemoveOwner(aOwner: TObject);
var
  i: Integer;
  lRemoved: Boolean;
begin
  lRemoved:=False;
  for i:=FFields.Count-1 downto 0 do
    if TOhsField(FFields[i]).FOwner=aOwner then
    begin
      TOhsField(FFields[i]).Free;
      FFields.Delete(i);
      lRemoved:=True;
    end;
  if lRemoved and Assigned(FOnFieldsChanged) then
    FOnFieldsChanged(Self);
end;

procedure TOhsDataRegistry.FieldsChanged;
begin
  if Assigned(FOnValuesChanged) then
    FOnValuesChanged(Self);
end;

function TOhsDataRegistry.StoredValue(const aKey: string): string;
begin
  Result:='';
  if Assigned(FOnGetValue) and (Trim(aKey)<>'') then
    try
      Result:=FOnGetValue(aKey);
    except
      on E: Exception do
      begin
        Result:='';
        Log(Format('Cannot read %s: %s',[aKey,E.Message]));
      end;
    end;
end;

function TOhsDataRegistry.StoreValue(const aKey, aJson: string): Boolean;
var
  lWhyNot: string;
begin
  if not Assigned(FOnSetValue) then
    lWhyNot:='the host keeps no values'
  else if Trim(aKey)='' then
    lWhyNot:='a key is needed'
  else
    try
      lWhyNot:=FOnSetValue(aKey,aJson);
    except
      on E: Exception do
        lWhyNot:=E.Message;
    end;
  Result:=lWhyNot='';
  if not Result then
    Log(Format('Cannot keep %s: %s',[aKey,lWhyNot]));
end;

function TOhsDataRegistry.WriteRecords(const aRecordSet, aChange: string): string;
begin
  if not Assigned(FOnWrite) then
    Result:='the host takes no changes'
  else
    try
      Result:=FOnWrite(aRecordSet,aChange);
    except
      on E: Exception do
        Result:=E.Message;
    end;
  if Result<>'' then
    Log(Format('Cannot change %s: %s',[aRecordSet,Result]));
end;

function TOhsDataRegistry.SetKeyOptions(const aKey: string; aOptions: Integer): Boolean;
var
  lWhyNot: string;
begin
  if not Assigned(FOnKeyOptions) then
    lWhyNot:='the host keeps no values'
  else if Trim(aKey)='' then
    lWhyNot:='a key is needed'
  else
    try
      lWhyNot:=FOnKeyOptions(aKey,aOptions);
    except
      on E: Exception do
        lWhyNot:=E.Message;
    end;
  Result:=lWhyNot='';
  if not Result then
    Log(Format('Cannot set the options of %s: %s',[aKey,lWhyNot]));
end;

end.
