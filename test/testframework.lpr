program testframework;

{ Checks the parts of ohsPluginFramework that need no screen: locations, the
  registry with a fake adapter, plugin life cycle and the ohsMultiGrid adapter's
  provider. Pass the plugins folder of the demo to also load the plugin libraries:

    testframework.exe ..\demo\fresnel\out\i386-win32\plugins

  Ends with "TESTS PASSED" and exit code 0, or lists the failures and exits with 1. }

{$mode Delphi}{$H+}
{$apptype console}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  Classes, SysUtils, fpjson, jsonparser, FPImage, FPWritePNG,
  ohsmultigrid.data, ohsmultigrid.grid,
  ohs.plugin.api, ohs.plugin.helpers, ohs.plugin.data, ohs.plugin.registry, ohs.plugin.manager,
  ohs.plugin.drawing, ohs.plugin.scene, ohs.plugin.properties, ohs.plugin.clipboard,
  ohs.plugin.fresnel.multigrid;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(aOk: Boolean; const aWhat: string);
begin
  Inc(Checks);
  if not aOk then
  begin
    Inc(Failures);
    Writeln('  FAIL  ',aWhat);
  end;
end;

type
  { Records what it is asked to show, as 'location|caption' lines. }
  TFakeAdapter = class(TOhsUIAdapter)
  public
    Kind: string;
    Shown: TStringList;
    Updates: Integer;
    constructor Create(const aKind: string);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    procedure Remove(aItem: TOhsContribution); override;
    procedure Update(aItem: TOhsContribution); override;
    procedure AddContext(aContext: TOhsContext); override;
  end;

  TTestPlugin = class(TOhsPlugin)
  public
    Executed: string;
    Events: Integer;
    Cmd: TOhsCommand;
    procedure Run(Sender: TOhsCommand; const aContext: IOhsContext);
    procedure Event(const aEvent: string; const aContext: IOhsContext);
    function Cell(const aRow: IOhsContext; const aField: string): string;
  protected
    procedure DoInitialize; override;
  end;

constructor TFakeAdapter.Create(const aKind: string);
begin
  inherited Create;
  Kind:=aKind;
  Shown:=TStringList.Create;
end;

destructor TFakeAdapter.Destroy;
begin
  inherited Destroy; // unregisters first, which calls Remove
  Shown.Free;
end;

function TFakeAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=aLocation.Kind=Kind;
end;

procedure TFakeAdapter.Add(aItem: TOhsContribution);
var
  lCaption: string;
begin
  if aItem.Kind=ockCommand then
    lCaption:=aItem.ReadCommand.Caption
  else
    lCaption:=aItem.Caption;
  // keep the order the registry asks for
  Shown.InsertObject(Registry.IndexAt(aItem),aItem.Location.Text+'|'+lCaption,aItem);
  aItem.Element:=Self;
end;

procedure TFakeAdapter.Remove(aItem: TOhsContribution);
var
  i: Integer;
begin
  i:=Shown.IndexOfObject(aItem);
  if i>=0 then
    Shown.Delete(i);
end;

procedure TFakeAdapter.Update(aItem: TOhsContribution);
begin
  Inc(Updates);
end;

procedure TFakeAdapter.AddContext(aContext: TOhsContext);
begin
  aContext.SetValue('fake.'+Kind,'yes');
end;

procedure TTestPlugin.Run(Sender: TOhsCommand; const aContext: IOhsContext);
begin
  Executed:=OhsContextValue(aContext,OHS_CTX_LOCATION)+'/'+OhsContextValue(aContext,'fake.toolbar');
end;

procedure TTestPlugin.Event(const aEvent: string; const aContext: IOhsContext);
begin
  Inc(Events);
end;

function TTestPlugin.Cell(const aRow: IOhsContext; const aField: string): string;
begin
  Result:=aField+'@'+OhsContextValue(aRow,OHS_CTX_ROW)+'/'+OhsContextValue(aRow,'key');
end;

procedure TTestPlugin.DoInitialize;
begin
  Cmd:=TOhsCommand.Create('t.run','Run',Run);
  AddCommand('toolbar:main',Cmd,OHS_SIZE_DEFAULT,20);
  AddCommand('toolbar:main',TOhsCommand.Create('t.first','First'),OHS_SIZE_DEFAULT,10);
  AddCommand('later:x',TOhsCommand.Create('t.later','Later'));
  Subscribe('ping',Event);
end;

procedure TestLocations;
var
  l: TOhsLocation;
begin
  l:=OhsParseLocation('ribbon:Home/My Group');
  Check((l.Kind='ribbon') and (l.Target='Home') and (l.Part(1)='My Group') and (l.PartCount=2),'parse ribbon location');
  l:=OhsParseLocation('Ribbon.Quick:');
  Check((l.Kind='ribbon.quick') and (l.PartCount=0),'parse location without target');
  l:=OhsParseLocation('menu:grid.context');
  Check((l.Kind='menu') and (l.Target='grid.context'),'dots belong to the target');
end;

procedure TestRegistry;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lToolbar, lLater: TFakeAdapter;
  lPlugin: TTestPlugin;
  lRef: IOhsPlugin;
  lLoaded: TOhsLoadedPlugin;
  lHost: IOhsHost;
  i: Integer;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lToolbar:=TFakeAdapter.Create('toolbar');
  lLater:=TFakeAdapter.Create('later');
  try
    lRegistry.RegisterAdapter(lToolbar);
    lPlugin:=TTestPlugin.Create('test.plugin','Test','1');
    lRef:=lPlugin;
    lLoaded:=lManager.AddPlugin(lRef);
    Check(lLoaded<>nil,'in-process plugin added');
    Check(lManager.AddPlugin(TTestPlugin.Create('test.plugin','Again','1'))=nil,'same id refused');
    Check(lToolbar.Shown.CommaText='toolbar:main|First,toolbar:main|Run','order by order, not by arrival: '+lToolbar.Shown.CommaText);
    Check(lRegistry.HasLocation('toolbar:main') and not lRegistry.HasLocation('later:x'),'HasLocation');

    // a location that appears later gets what was waiting for it
    lRegistry.RegisterAdapter(lLater);
    Check(lLater.Shown.CommaText='later:x|Later','pending contribution handed over');

    // run a command as an adapter does
    for i:=0 to lRegistry.Count-1 do
      if lRegistry.Items[i].ReadCommand.Id='t.run' then
        lToolbar.Execute(lRegistry.Items[i]);
    Check(lPlugin.Executed='toolbar:main/yes','command gets location and adapter context: '+lPlugin.Executed);

    lPlugin.Cmd.Caption:='Run now';
    lPlugin.Cmd.Changed;
    Check(lToolbar.Updates=1,'CommandChanged reaches the adapter');

    lRegistry.Publish('ping');
    lRegistry.Publish('other');
    Check(lPlugin.Events=1,'event delivered to its subscriber only');

    lHost:=lLoaded.Site; // a plugin keeping its host after it is unloaded
    lManager.UnloadPlugin(lLoaded);
    Check(lRegistry.Count=0,'unload removes every contribution');
    Check((lToolbar.Shown.Count=0) and (lLater.Shown.Count=0),'adapters asked to remove them');
    lRegistry.Publish('ping');
    Check(lPlugin.Events=1,'no events after unload');
    Check(lHost.UI.AddCommand('toolbar:main',TOhsCommand.Create('x','x'),0,0)=0,'a detached host does nothing');
    lHost:=nil;
    lRef:=nil;
  finally
    lManager.Free;
    lToolbar.Free;
    lLater.Free;
    lRegistry.Free;
  end;
end;

type
  { A host with two activities, and a check that refuses the key 'code'. }
  THostData = class
  public
    Opened: string;
    FieldChanges, ValueChanges: Integer;
    function Activities(const aFilter: IOhsContext): TOhsRecords;
    function CheckField(const aRecordSet, aKey: string): string;
    procedure FieldsChanged(Sender: TObject);
    procedure ValuesChanged(Sender: TObject);
  end;

  TDataPlugin = class(TOhsPlugin)
  public
    Handle: Integer;
    function Twice(const aField: string; aRecord, aDecimals: Integer): string;
    function TwiceValue(const aField: string; aRecord: Integer; out aValue: Double): Boolean;
    function Total(const aField: string; aValue: Double): string;
  protected
    procedure DoInitialize; override;
  end;

function THostData.Activities(const aFilter: IOhsContext): TOhsRecords;
begin
  Opened:=OhsContextValue(aFilter,'days');
  Result:=TOhsRecords.Create('activities',['code','name','duration','start','critical'],
    [OHS_VALUE_TEXT,OHS_VALUE_TEXT,OHS_VALUE_NUMBER,OHS_VALUE_DATE,OHS_VALUE_BOOLEAN]);
  Result.AddRecord(0);
  Result.Put('code','A100');
  Result.Put('name','Pour '#$C3#$A9);
  Result.PutNumber('duration',5);
  Result.PutDate('start',EncodeDate(2027,1,4));
  Result.PutBoolean('critical',True);
  Result.AddRecord(1);
  Result.Put('code','A200');
  Result.PutNumber('duration',2.5);
  Result.PutBoolean('critical',False);
end;

function THostData.CheckField(const aRecordSet, aKey: string): string;
begin
  if SameText(aKey,'code') then
    Result:='the host has it'
  else
    Result:='';
end;

procedure THostData.FieldsChanged(Sender: TObject);
begin
  Inc(FieldChanges);
end;

procedure THostData.ValuesChanged(Sender: TObject);
begin
  Inc(ValueChanges);
end;

function TDataPlugin.Twice(const aField: string; aRecord, aDecimals: Integer): string;
var
  lValue: Double;
begin
  if TwiceValue(aField,aRecord,lValue) then
    Result:=FloatToStr(lValue)+'/'+IntToStr(aDecimals)
  else
    Result:='';
end;

function TDataPlugin.TwiceValue(const aField: string; aRecord: Integer; out aValue: Double): Boolean;
var
  lReader: TOhsRecordReader;
  i: Integer;
begin
  aValue:=0;
  lReader:=TOhsRecordReader.Create(OpenRecords('activities',[]));
  try
    i:=0;
    while (i<lReader.Count) and (lReader.RecordNumber(i)<>aRecord) do
      Inc(i);
    Result:=i<lReader.Count;
    if Result then
      aValue:=lReader.Number(i,'duration')*2;
  finally
    lReader.Free;
  end;
end;

function TDataPlugin.Total(const aField: string; aValue: Double): string;
begin
  Result:='T'+FloatToStr(aValue);
end;

procedure TDataPlugin.DoInitialize;
begin
  Handle:=AddField('activities','twice','Twice',OHS_VALUE_NUMBER,60,Twice,TwiceValue,Total);
end;

procedure TestData;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostData;
  lPlugin: TDataPlugin;
  lOther: TDataPlugin;
  lRecords: IOhsRecords;
  lReader: TOhsRecordReader;
  lField: TOhsField;
  lValue: Double;
  lData: IOhsDataAccess;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostData.Create;
  try
    lRegistry.Data.RegisterRecords('activities',lHost.Activities);
    lRegistry.Data.OnCheckField:=lHost.CheckField;
    lRegistry.Data.OnFieldsChanged:=lHost.FieldsChanged;
    lRegistry.Data.OnValuesChanged:=lHost.ValuesChanged;
    lPlugin:=TDataPlugin.Create('data.plugin','Data','1');
    lManager.AddPlugin(lPlugin);
    Check(Supports(lPlugin.Host,IOhsDataAccess,lData),'the host lends data');
    if lData<>nil then
      Check(OhsStr(lData.GetRecordSets)='activities','record set names: '+OhsStr(lData.GetRecordSets));
    lData:=nil;
    Check(lPlugin.OpenRecords('nothing',[])=nil,'an unknown record set is nil');

    lRecords:=lPlugin.OpenRecords('activities',['code','a200','days','3']);
    Check((lRecords<>nil) and (lRecords.GetRecordCount=1),'a field filter keeps matching records, ignoring case');
    Check(lHost.Opened='3','a parameter reaches the source');
    if lRecords<>nil then
    begin
      Check(lRecords.GetRecordNumber(0)=1,'the record keeps its number');
      Check(OhsStr(lRecords.GetText(0,lRecords.FieldIndex('duration')))='2.5','numbers with a point');
      Check(lRecords.GetFieldKind(lRecords.FieldIndex('start'))=OHS_VALUE_DATE,'field kinds');
      Check(OhsStr(lRecords.GetText(0,lRecords.FieldIndex('start')))='','no date is empty');
      Check(OhsStr(lRecords.GetText(5,0))='','out of range is empty');
    end;
    lRecords:=nil;
    lReader:=TOhsRecordReader.Create(lPlugin.OpenRecords('activities',[]));
    try
      Check(lReader.Count=2,'all records without a filter');
      Check(lReader.Text(0,'start')='2027-01-04','dates as yyyy-mm-dd: '+lReader.Text(0,'start'));
      Check(lReader.Number(0,'start')=EncodeDate(2027,1,4),'dates as days');
      Check(lReader.Text(0,'critical')='true','booleans');
      Check(lReader.Text(0,'name')='Pour '#$C3#$A9,'UTF-8 text');
      Check(lReader.Find('code','A200')=1,'find');
      Check(lReader.Text(0,'nope')='','an unknown field is empty');
    finally
      lReader.Free;
    end;

    Check(lPlugin.Handle<>0,'field added');
    Check(lHost.FieldChanges=1,'the host hears of the field');
    lField:=lRegistry.Data.FindField('ACTIVITIES','Twice');
    Check(lField<>nil,'the host finds it, ignoring case');
    if lField<>nil then
    begin
      Check(lField.Text(1,2)='5/2','its text comes from the plugin: '+lField.Text(1,2));
      Check(lField.Number(0,lValue) and (lValue=10),'its value');
      Check(not lField.Number(7,lValue),'no value for an unknown record');
      Check(lField.TotalText(3)='T3','its total');
      Check((lField.Kind=OHS_VALUE_NUMBER) and (lField.Width=60) and (lField.Title='Twice'),'what it is');
    end;
    lOther:=TDataPlugin.Create('data.other','Other','1');
    lManager.AddPlugin(lOther);
    Check(lOther.Handle=0,'a key another plugin has is refused');
    Check(lOther.AddField('activities','code','Code',OHS_VALUE_TEXT,40,lOther.Twice)=0,'a key the host refuses');
    Check(lOther.AddField('nothing','x','X',OHS_VALUE_TEXT,40,lOther.Twice)=0,'a field needs a record set');

    Check(lPlugin.DataVersion=0,'version');
    lRegistry.Data.DataChanged;
    Check((lPlugin.DataVersion=1) and (lHost.ValueChanges=1),'a change raises the version and tells about values');
    lPlugin.FieldsChanged;
    Check(lHost.ValueChanges=2,'a plugin says its values changed');

    lManager.UnloadAll;
    Check(lRegistry.Data.FieldCount=0,'fields go with their plugin');
    Check(lHost.FieldChanges=2,'and the host hears of it');
  finally
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

type
  { A document that keeps values, refusing the key 'title'. }
  THostStore = class
  public
    Values: TStringList;
    constructor Create;
    destructor Destroy; override;
    function GetValue(const aKey: string): string;
    function SetValue(const aKey, aJson: string): string;
    function Write(const aRecordSet, aChange: string): string;
    function KeyOptions(const aKey: string; aOptions: Integer): string;
  end;

constructor THostStore.Create;
begin
  inherited Create;
  Values:=TStringList.Create;
end;

destructor THostStore.Destroy;
begin
  Values.Free;
  inherited Destroy;
end;

function THostStore.GetValue(const aKey: string): string;
begin
  Result:=Values.Values[aKey];
end;

function THostStore.SetValue(const aKey, aJson: string): string;
begin
  if aKey='title' then
    Exit('the host keeps it');
  Values.Values[aKey]:=aJson;
  Result:='';
end;

function THostStore.Write(const aRecordSet, aChange: string): string;
begin
  if aRecordSet<>'expenses' then
    Exit('no changes to '+aRecordSet);
  Values.Values['written']:=aChange;
  Result:='';
end;

function THostStore.KeyOptions(const aKey: string; aOptions: Integer): string;
begin
  Values.Values['options.'+aKey]:=IntToStr(aOptions);
  Result:='';
end;

procedure TestStore;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostStore;
  lPlugin: TDataPlugin;
  lStore: IOhsStore;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostStore.Create;
  try
    lPlugin:=TDataPlugin.Create('store.plugin','Store','1');
    lManager.AddPlugin(lPlugin);
    Check(not lPlugin.StoreValue('budget','{"a":1}'),'no store without the host''s methods');
    Check(lPlugin.StoredValue('budget')='','nothing kept');
    lRegistry.Data.OnGetValue:=lHost.GetValue;
    lRegistry.Data.OnSetValue:=lHost.SetValue;
    Check(Supports(lPlugin.Host,IOhsStore,lStore),'the host has a store');
    lStore:=nil;
    Check(lPlugin.StoreValue('budget','{"a":1}'),'a value kept');
    Check(lPlugin.StoredValue('budget')='{"a":1}','and read back: '+lPlugin.StoredValue('budget'));
    Check(not lPlugin.StoreValue('title','"x"'),'a key of the host is refused');
    Check(not lPlugin.StoreValue('','1'),'a key is needed');
    Check(OHS_EVENT_PROJECT_CHANGED='project.changed','event names');
    Check(lPlugin.WriteRecords('expenses','{}')='the host takes no changes','no changes without OnWrite');
    lRegistry.Data.OnWrite:=lHost.Write;
    lRegistry.Data.OnKeyOptions:=lHost.KeyOptions;
    Check(lPlugin.WriteRecords('expenses','{"a":1}')='','a change');
    Check(lHost.Values.Values['written']='{"a":1}','reaches the host');
    Check(lPlugin.WriteRecords('prices','{}')='no changes to prices','and why not');
    Check(lPlugin.SetKeyOptions('budget',OHS_KEY_PROGRESS) and (lHost.Values.Values['options.budget']='1'),'key options');
    lManager.UnloadAll;
  finally
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

type
  { A chart that shows series: what it would draw of the one shown. }
  TFakeChart = class(TFakeAdapter)
  public
    Drawn: string;
    function ShowsSeries: Boolean; override;
    procedure Update(aItem: TOhsContribution); override;
  end;

  TSeriesPlugin = class(TOhsPlugin)
  public
    Asked: string;
    function Amounts(aPeriod: Integer; aFirstDay, aLastDay: TDateTime): string;
  protected
    procedure DoInitialize; override;
  end;

function TFakeChart.ShowsSeries: Boolean;
begin
  Result:=True;
end;

procedure TFakeChart.Update(aItem: TOhsContribution);
begin
  inherited Update(aItem);
  if aItem.Shown then
    Drawn:=aItem.Caption+':'+aItem.SeriesText(OHS_PERIOD_MONTH,'2026-01-01','2026-03-31')
  else
    Drawn:='';
end;

procedure TSeriesPlugin.DoInitialize;
begin
end;

function TSeriesPlugin.Amounts(aPeriod: Integer; aFirstDay, aLastDay: TDateTime): string;
begin
  Asked:=IntToStr(aPeriod)+' '+OhsDateText(aFirstDay)+' '+OhsDateText(aLastDay);
  Result:='Subtitle'#10+OhsSeriesLine(EncodeDate(2026,1,1),EncodeDate(2026,2,1),100,100,'100')
    +OhsSeriesLine(EncodeDate(2026,2,1),EncodeDate(2026,3,1),50.5,150.5);
end;

procedure TestSeries;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lChart: TFakeChart;
  lOther: TFakeAdapter;
  lPlugin: TSeriesPlugin;
  lA, lB: Integer;
  lSubtitle: string;
  lPeriods: TOhsSeriesPeriods;
begin
  OhsParseSeries('Sub'#10'2026-01-01'#9'2026-02-01'#9'12.5'#9'12.5'#9'twelve'#10'bad line'#10
    +'2026-02-01'#9'2026-03-01'#9'1'#9'13.5'#10,lSubtitle,lPeriods);
  Check((lSubtitle='Sub') and (Length(lPeriods)=2),'a series read, the bad line left out');
  Check((lPeriods[0].StartDate=EncodeDate(2026,1,1)) and (lPeriods[0].EndDate=EncodeDate(2026,2,1))
    and (lPeriods[0].Amount=12.5) and (lPeriods[0].Text='twelve') and (lPeriods[1].Total=13.5)
    and (lPeriods[1].Text=''),'its periods');
  Check(OhsSeriesLine(EncodeDate(2026,1,1),EncodeDate(2026,1,8),1.5,2,'a'#9'b')
    ='2026-01-01'#9'2026-01-08'#9'1.5'#9'2'#9'a b'#10,'a line of a period');
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lChart:=TFakeChart.Create('chart');
  lOther:=TFakeAdapter.Create('toolbar');
  try
    lRegistry.RegisterAdapter(lChart);
    lRegistry.RegisterAdapter(lOther);
    lPlugin:=TSeriesPlugin.Create('series.plugin','Series','1');
    lManager.AddPlugin(lPlugin);
    Check(lPlugin.AddSeries('toolbar:main','Costs',lPlugin.Amounts)=0,'no series where nothing shows them');
    Check(lPlugin.AddSeries('none:x','Costs',lPlugin.Amounts)=0,'nor where there is nothing');
    lA:=lPlugin.AddSeries('chart:main','Costs',lPlugin.Amounts);
    lB:=lPlugin.AddSeries('chart:main','Work',lPlugin.Amounts);
    Check((lA<>0) and (lB<>0),'series on a chart');
    Check(lChart.Drawn='','not shown until asked');
    lPlugin.ShowSeries(lA,True);
    Check(lPlugin.Asked='2 2026-01-01 2026-03-31','asked for the periods and days of the chart: '+lPlugin.Asked);
    Check(Copy(lChart.Drawn,1,16)='Costs:Subtitle'#10'2','drawn: '+lChart.Drawn);
    lPlugin.ShowSeries(lB,True);
    Check((Copy(lChart.Drawn,1,5)='Work:') and not lRegistry.Find(lA).Shown,'one at a time');
    lChart.Updates:=0;
    lPlugin.SeriesChanged(lB);
    Check(lChart.Updates=1,'SeriesChanged reaches the chart');
    lPlugin.ShowSeries(lB,False);
    Check(lChart.Drawn='','taken away');
    lPlugin.Host.UI.Remove(lA);
    Check(lRegistry.Find(lA)=nil,'removed as any contribution');
    lManager.UnloadAll;
    Check(lRegistry.Count=0,'and with its plugin');
  finally
    lManager.Free;
    lRegistry.Free;
    lOther.Free;
    lChart.Free;
  end;
end;

type
  { The licences a host knows: none, until Allow. }
  THostLicenses = class
  public
    Allow: Boolean;
    Asked: Integer;
    function Check(const aFileName: string; aProduct: Integer; out aReason: string): Boolean;
  end;

function THostLicenses.Check(const aFileName: string; aProduct: Integer; out aReason: string): Boolean;
begin
  Asked:=aProduct;
  Result:=Allow;
  if not Result then
    aReason:=Format('no licence for %d',[aProduct]);
end;

procedure TestLibraries(const aDir: string);
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lToolbar: TFakeAdapter;
  lHello: TOhsLoadedPlugin;
  lLicenses: THostLicenses;
  lHelloFile: string;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lToolbar:=TFakeAdapter.Create('toolbar');
  try
    lRegistry.RegisterAdapter(lToolbar);
    Check(lManager.LoadFromDirectory(aDir)=2,'two plugin libraries load: '+lManager.LastError);
    lHello:=lManager.FindPlugin('com.owlhat.demo.hello');
    Check(lHello<>nil,'hello plugin found by id');
    lHelloFile:='';
    if lHello<>nil then
      lHelloFile:=lHello.FileName;
    Check(lToolbar.Shown.Count=3,'hello plugin put three items on the toolbar');
    Check(lRegistry.Count>3,'and kept the others for locations to come');
    if lHello<>nil then
      Check(lManager.LoadPlugin(lHello.FileName)=nil,'loading it twice is refused');
    Check(lManager.LoadPlugin(ParamStr(0))=nil,'a library without the entry point is refused');
    if lHello<>nil then
      Check(lHello.Product=900,'hello says which product its licence is for');
    Check((lManager.Count<2) or (lManager[0].Product=0) or (lManager[1].Product=0),
      'the other needs no licence');
    lManager.UnloadAll;
    Check((lRegistry.Count=0) and (lToolbar.Shown.Count=0),'libraries unloaded cleanly');
    // A host that checks licences: hello is refused before its code runs, the other loads.
    lLicenses:=THostLicenses.Create;
    try
      lManager.OnLicense:=lLicenses.Check;
      Check(lManager.LoadFromDirectory(aDir)=1,'only the plugin without a licence need loads');
      Check(lManager.FindPlugin('com.owlhat.demo.hello')=nil,'hello is not loaded');
      Check(lLicenses.Asked=900,'the host was asked about its product');
      Check(Pos('no licence for 900',lManager.LastError)>0,'and says why: '+lManager.LastError);
      Check(lToolbar.Shown.Count=0,'hello added nothing');
      lLicenses.Allow:=True;
      lHello:=lManager.LoadPlugin(lHelloFile);
      Check(lHello<>nil,'with a licence it loads');
      lManager.UnloadAll;
      lManager.OnLicense:=nil;
    finally
      lLicenses.Free;
    end;
  finally
    lManager.Free;
    lToolbar.Free;
    lRegistry.Free;
  end;
end;

procedure TestMultiGrid;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lGrid: TohsMultiGrid;
  lProvider: TohsMultiGridTableProvider;
  lAdapter: TOhsMultiGridAdapter;
  lPlugin: TTestPlugin;
  lField: string;
  i: Integer;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lGrid:=TohsMultiGrid.Create(nil);
  lProvider:=TohsMultiGridTableProvider.Create(nil);
  try
    lProvider.Fields.CommaText:='name,qty';
    lProvider.AddRow(['A','1']);
    lProvider.AddRow(['B','2']);
    lGrid.AddColumn('Name','name',80);
    lGrid.Provider:=lProvider;
    lAdapter:=TOhsMultiGridAdapter.Create('orders',lGrid);
    lAdapter.OnRowContext:=nil;
    lRegistry.RegisterAdapter(lAdapter);
    Check(lGrid.Provider<>lProvider,'adapter stands in front of the provider');
    Check(lGrid.Provider.GetCellText(1,'name')='B','host cells pass through');
    lPlugin:=TTestPlugin.Create('grid.plugin','Grid','1');
    lManager.AddPlugin(lPlugin);
    lPlugin.AddColumn('grid:orders','Extra','extra',60,lPlugin.Cell);
    Check(lGrid.Columns.Count=2,'plugin column added to the grid');
    lField:=lGrid.Columns[1].FieldName;
    Check(lGrid.Provider.GetCellText(1,lField)='extra@1/','plugin cell text: '+lGrid.Provider.GetCellText(1,lField));
    Check(not lGrid.Provider.CanEditCell(1,lField),'plugin cells are read only');
    lManager.UnloadAll;
    Check(lGrid.Columns.Count=1,'column gone with the plugin');
    lAdapter.Free;
    Check(lGrid.Provider=lProvider,'provider restored when the adapter goes');
    i:=lGrid.Columns.Count;
    Check(i=1,'grid untouched');
  finally
    lManager.Free;
    lGrid.Free;
    lProvider.Free;
    lRegistry.Free;
  end;
end;
type
  { Preferences and a file dialog as a host keeps and shows them. }
  THostPreferences = class
  public
    Values: TStringList;
    Asked: string;
    constructor Create;
    destructor Destroy; override;
    function GetPreference(const aPlugin, aKey: string): string;
    function SetPreference(const aPlugin, aKey, aJson: string): string;
    function FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
  end;

constructor THostPreferences.Create;
begin
  inherited Create;
  Values:=TStringList.Create;
end;

destructor THostPreferences.Destroy;
begin
  Values.Free;
  inherited Destroy;
end;

function THostPreferences.GetPreference(const aPlugin, aKey: string): string;
begin
  Result:=Values.Values[aPlugin+'/'+aKey];
end;

function THostPreferences.SetPreference(const aPlugin, aKey, aJson: string): string;
begin
  if aJson='nonsense' then
    Exit('not JSON');
  Values.Values[aPlugin+'/'+aKey]:=aJson;
  Result:='';
end;

function THostPreferences.FileDialog(aSave: Boolean; const aTitle, aFilter, aFileName: string): string;
begin
  Asked:=BoolToStr(aSave,'save','open')+'|'+aTitle+'|'+aFilter+'|'+aFileName;
  if aTitle='Cancel' then
    Result:=''
  else
    Result:='C:\out\'+aFileName;
end;

type
  { A plugin that refuses to start, as one without its licence does. }
  TRefusingPlugin = class(TOhsPlugin)
  protected
    procedure DoInitialize; override;
  end;

procedure TRefusingPlugin.DoInitialize;
begin
  raise Exception.Create('no licence for the refusing plugin');
end;

procedure TestRefusal;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  try
    Check(lManager.AddPlugin(TRefusingPlugin.Create('test.refusing','Refusing','1.0'))=nil,
      'a plugin that raises in DoInitialize does not load');
    Check(lManager.LastError='no licence for the refusing plugin',
      'and its own reason is the error: '+lManager.LastError);
    Check(lManager.Count=0,'nothing kept');
  finally
    lManager.Free;
    lRegistry.Free;
  end;
end;

procedure TestPreferences;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostPreferences;
  lPlugin: TDataPlugin;
  lPreferences: IOhsPreferences;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostPreferences.Create;
  try
    lPlugin:=TDataPlugin.Create('prefs.plugin','Preferences','1');
    lManager.AddPlugin(lPlugin);
    Check(not lPlugin.SetPreference('etc','true'),'no preferences without the host''s methods');
    Check(lPlugin.Preference('etc')='','none kept');
    Check(lPlugin.FileDialog(True,'Export','CSV (*.csv)|*.csv','a.csv')='','no file without a dialog');
    lRegistry.OnGetPreference:=lHost.GetPreference;
    lRegistry.OnSetPreference:=lHost.SetPreference;
    lRegistry.OnFileDialog:=lHost.FileDialog;
    Check(Supports(lPlugin.Host,IOhsPreferences,lPreferences),'the host has preferences');
    lPreferences:=nil;
    Check(lPlugin.SetPreference('etc','true'),'a preference kept');
    Check(lHost.Values.Values['prefs.plugin/etc']='true','by the plugin''s id: '+lHost.Values.Text);
    Check(lPlugin.Preference('etc')='true','and read back');
    Check(not lPlugin.SetPreference('etc','nonsense'),'the host may refuse');
    Check(not lPlugin.SetPreference('','1'),'a key is needed');
    Check(lPlugin.FileDialog(True,'Export','CSV (*.csv)|*.csv','a.csv')='C:\out\a.csv','the file picked');
    Check(lHost.Asked='save|Export|CSV (*.csv)|*.csv|a.csv','what the host was asked: '+lHost.Asked);
    Check(lPlugin.FileDialog(False,'Cancel','','b.csv')='','cancelled');
    lManager.UnloadAll;
  finally
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

type
  { The host's side of timers: which run, and ticks by hand. }
  THostTimers = class
  public
    Running: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Start(aHandle, aIntervalMs: Integer);
    procedure Stop(aHandle: Integer);
  end;

  { A plugin that counts its timer's ticks, and stops it at the third. }
  TTimerPlugin = class(TOhsPlugin)
  public
    Ticks: Integer;
    Timer: Integer;
    procedure Tick(aHandle: Integer);
  protected
    procedure DoInitialize; override;
  end;

constructor THostTimers.Create;
begin
  inherited Create;
  Running:=TStringList.Create;
end;

destructor THostTimers.Destroy;
begin
  Running.Free;
  inherited Destroy;
end;

procedure THostTimers.Start(aHandle, aIntervalMs: Integer);
begin
  Running.Values[IntToStr(aHandle)]:=IntToStr(aIntervalMs);
end;

procedure THostTimers.Stop(aHandle: Integer);
begin
  if Running.IndexOfName(IntToStr(aHandle))>=0 then
    Running.Delete(Running.IndexOfName(IntToStr(aHandle)));
end;

procedure TTimerPlugin.DoInitialize;
begin
end;

procedure TTimerPlugin.Tick(aHandle: Integer);
begin
  Inc(Ticks);
  if Ticks=3 then
    StopTimer(aHandle);
end;

procedure TestTimersAndLevel;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostTimers;
  lPlugin, lOther: TTimerPlugin;
  lTimers: IOhsTimers;
  lHandle: Integer;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostTimers.Create;
  try
    lPlugin:=TTimerPlugin.Create('timer.plugin','Timers','1');
    lManager.AddPlugin(lPlugin);
    // The feature level and the host's keys
    Check(lPlugin.ApiLevel=OHS_API_LEVEL,'the registry gives its level: '+IntToStr(lPlugin.ApiLevel));
    lRegistry.Info.Values[OHS_HOST_APILEVEL]:='';
    Check(lPlugin.ApiLevel=1,'a host that gives none is at level 1');
    Check(not lPlugin.Batch,'not batch');
    Check(lPlugin.Option('iterations')='','no option');
    lRegistry.Info.Values[OHS_HOST_BATCH]:='true';
    lRegistry.Info.Values[OHS_HOST_OPTION+'iterations']:='500';
    Check(lPlugin.Batch,'batch');
    Check(lPlugin.Option('iterations')='500','an option');
    Check(lPlugin.HostInfo(OHS_HOST_UI)='none','host info');
    // No timers without the host's methods
    Check(Supports(lPlugin.Host,IOhsTimers,lTimers),'the site has IOhsTimers');
    lTimers:=nil;
    Check(lPlugin.StartTimer(100,lPlugin.Tick)=0,'no timer without the host''s methods');
    lRegistry.OnStartTimer:=lHost.Start;
    lRegistry.OnStopTimer:=lHost.Stop;
    lPlugin.Timer:=lPlugin.StartTimer(5,lPlugin.Tick);
    Check(lPlugin.Timer<>0,'a timer');
    Check(lHost.Running.Values[IntToStr(lPlugin.Timer)]='10','started by the host, at least 10 ms: '+lHost.Running.Text);
    Check(lRegistry.TimerTick(lPlugin.Timer) and (lPlugin.Ticks=1),'a tick');
    Check(lRegistry.TimerTick(lPlugin.Timer) and (lPlugin.Ticks=2),'another');
    Check(lRegistry.TimerTick(lPlugin.Timer) and (lPlugin.Ticks=3),'the third, which stops it');
    Check(lHost.Running.Count=0,'the host''s timer stopped');
    Check(not lRegistry.TimerTick(lPlugin.Timer) and (lPlugin.Ticks=3),'no tick after the stop');
    Check(lRegistry.TimerCount=0,'none left');
    // Another plugin cannot stop a timer it does not own; unloading stops them
    lOther:=TTimerPlugin.Create('timer.other','Other','1');
    lManager.AddPlugin(lOther);
    lHandle:=lPlugin.StartTimer(250,lPlugin.Tick);
    lOther.Timer:=lOther.StartTimer(1000,lOther.Tick);
    Check(lRegistry.TimerCount=2,'two timers');
    lOther.StopTimer(lHandle);
    Check(lRegistry.TimerCount=2,'not another plugin''s timer');
    lManager.UnloadAll;
    Check(lRegistry.TimerCount=0,'unloading stops them');
    Check(lHost.Running.Count=0,'and the host''s: '+lHost.Running.Text);
  finally
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

type
  { A plugin with two pages to print, and the host that takes them. }
  TPrintPlugin = class(TOhsPlugin)
  public
    Asked: Double;
    function Count(aWidthMm, aHeightMm: Double): Integer;
    function Page(aIndex: Integer; aWidthMm, aHeightMm: Double): string;
  protected
    procedure DoInitialize; override;
  end;

  THostPrint = class
  public
    Title, Pages, PdfFile: string;
    procedure Preview(const aTitle: string; const aSource: IOhsPrintSource);
    function Pdf(const aTitle: string; const aSource: IOhsPrintSource; const aFileName: string): string;
  end;

procedure TPrintPlugin.DoInitialize;
begin
end;

function TPrintPlugin.Count(aWidthMm, aHeightMm: Double): Integer;
begin
  Asked:=aWidthMm;
  Result:=2;
end;

function TPrintPlugin.Page(aIndex: Integer; aWidthMm, aHeightMm: Double): string;
var
  b: TOhsDrawingBuilder;
begin
  b:=TOhsDrawingBuilder.Create(aWidthMm,aHeightMm);
  try
    b.Text('',0,0,10,OHS_ROLE_TEXT,'Page '+IntToStr(aIndex+1));
    Result:=b.AsText;
  finally
    b.Free;
  end;
end;

procedure THostPrint.Preview(const aTitle: string; const aSource: IOhsPrintSource);
var
  i: Integer;
begin
  Title:=aTitle;
  Pages:='';
  for i:=0 to aSource.PageCount(277,190)-1 do
    Pages:=Pages+OhsParseDrawing(OhsStr(aSource.Page(i,277,190))).Items[0].Text+';';
end;

function THostPrint.Pdf(const aTitle: string; const aSource: IOhsPrintSource; const aFileName: string): string;
begin
  PdfFile:=aFileName;
  if aFileName='' then
    Result:='no file'
  else
    Result:='';
end;

{ Display lists: written, read back, and the primitive under a point. }
procedure TestDrawing;
var
  b: TOhsDrawingBuilder;
  d: TOhsDrawing;
begin
  b:=TOhsDrawingBuilder.Create(100,50.5);
  try
    b.Rect('bar1',10,10,20,30,OHS_ROLE_BAR,OHS_ROLE_LINE);
    b.Line('',0,45,100,45,OHS_ROLE_AXIS,0.3);
    b.Poly('curve',[0,40, 50,20, 100,0],'#FF8000');
    b.Text('label',50,2,9,OHS_ROLE_TEXT,'P80'#9'tab'#10'line',odaCenter,True);
    d:=OhsParseDrawing(b.AsText);
  finally
    b.Free;
  end;
  Check((d.Width=100) and (d.Height=50.5),'the size');
  Check(Length(d.Items)=4,'four primitives: '+IntToStr(Length(d.Items)));
  Check((d.Items[0].Kind=odkRect) and (d.Items[0].W=20) and (d.Items[0].Fill=OHS_ROLE_BAR)
    and (d.Items[0].Color=OHS_ROLE_LINE),'a rect');
  Check((d.Items[1].Kind=odkLine) and (d.Items[1].X2=100) and (Abs(d.Items[1].Width-0.3)<1e-9),'a line');
  Check((d.Items[2].Kind=odkPoly) and (Length(d.Items[2].Points)=6) and (d.Items[2].Color='#FF8000'),'a polyline');
  Check((d.Items[3].Kind=odkText) and (d.Items[3].Align=odaCenter) and d.Items[3].Bold
    and (d.Items[3].Text='P80 tab line'),'a text, its tabs and line ends made spaces: '+d.Items[3].Text);
  Check(OhsDrawingHit(d,20,20)='bar1','in the bar');
  Check(OhsDrawingHit(d,50,20.5)='curve','on the curve');
  Check(OhsDrawingHit(d,90,45)='','a line without an id is not hit');
  Check(OhsDrawingHit(d,50,3)='label','on the text');
  Check(OhsDrawingHit(d,95,30)='','nothing');
  d:=OhsParseDrawing('size'#9'10'#9'10'#10'rect'#9'a'#9'x'#9'1'#9'1'#9'1'#10'bogus'#10'line'#9'b'#9'1'#9'1'#9'2'#9'2'#9'line');
  Check((Length(d.Items)=1) and (d.Items[0].Id='b'),'lines it cannot read are left out');
  Check(OhsDrawNumber(1/3)='0.333','a point and three decimals: '+OhsDrawNumber(1/3));
end;

{ IOhsPrint: the host gets the plugin's pages, and says why it cannot. }
procedure TestPrint;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostPrint;
  lPlugin: TPrintPlugin;
  lSource: IOhsPrintSource;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostPrint.Create;
  try
    lPlugin:=TPrintPlugin.Create('print.plugin','Print','1');
    lManager.AddPlugin(lPlugin);
    lSource:=TOhsPrintPages.Create(lPlugin.Count,lPlugin.Page);
    Check(lPlugin.CanPrint,'the site has IOhsPrint');
    Check(lPlugin.ExportPdf('Report',lSource,'x.pdf')='the host cannot print','without the host''s methods');
    Check(lPlugin.PrintPreview('Report',lSource) and (lHost.Title=''),'a preview that does nothing');
    lRegistry.OnPrintPreview:=lHost.Preview;
    lRegistry.OnPrintPdf:=lHost.Pdf;
    Check(lPlugin.PrintPreview('Report',lSource),'a preview');
    Check((lHost.Title='Report') and (lHost.Pages='Page 1;Page 2;'),'the pages: '+lHost.Pages);
    Check(lPlugin.Asked=277,'for the body''s width');
    Check(lPlugin.ExportPdf('Report',lSource,'out.pdf')='','written');
    Check(lHost.PdfFile='out.pdf','to the file');
    Check(lPlugin.ExportPdf('Report',lSource,'')='no file','what the host says');
    lSource:=nil;
  finally
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

{ Scenes: the builder's JSON, read back; events, marks and menus written and read. }
procedure TestScenes;
var
  lScene: TOhsSceneBuilder;
  lRoot, lItem, lShape: TJSONObject;
  lEvent: TOhsCanvasEvent;
  lMarks: TOhsMarks;
  lMenu: TOhsMenuLines;
  lText, lRead: string;
  i: Integer;
begin
  // Strings are UTF-8, as in a Fresnel program
  SetMultiByteConversionCodePage(CP_UTF8);
  lText:='Activit'#195#169' \\1'#10'two';
  lScene:=TOhsSceneBuilder.Create(True);
  try
    lScene.Layer('grid',True);
    lScene.Layer('content');
    lScene.Style('bar','#1F3864',0.18,'#8FB4E3','1110');
    lScene.Style('dots','#80808080',0,'','10');
    lScene.Style('dashdot','#808080',0,'','111010');
    lScene.Style('plain','#808080');
    lScene.GradientStyle('fade','',0,'#FFFFFF','#D6E4F5');
    lScene.Page(0,-297,420,297);
    lScene.Rulers(True);
    lScene.Pan(False);
    lScene.BeginItem('e "1"','content',5,'l r');
    lScene.Rect('bar',0.5,-6,40,6);
    lScene.Text('bar',0,-6,40,6,2.4,lText,odaCenter,True);
    lScene.BeginItem('e2','content');
    lScene.Shape('bar','{"type":"TLine2D","points":[[0,0],[1,1]]}');
    lScene.Remove('e7');
    lRoot:=GetJSON(lScene.AsText) as TJSONObject;
  finally
    lScene.Free;
  end;
  try
    Check(lRoot.Booleans['whole'] and lRoot.Booleans['rulers'] and not lRoot.Booleans['pan'],'a scene''s settings');
    Check(lRoot.Arrays['layers'].Objects[0].Booleans['locked'] and not lRoot.Arrays['layers'].Objects[1].Booleans['locked'],
      'its layers');
    Check(lRoot.Objects['styles'].Objects['bar'].Objects['brush'].Strings['color']='#FF8FB4E3','a style''s fill');
    Check(lRoot.Objects['styles'].Objects['bar'].Objects['pen'].Integers['width']=1,'and its line');
    Check(lRoot.Objects['styles'].Objects['fade'].Objects['pen'].Strings['style']='clear','a style without a line');
    Check((lRoot.Objects['styles'].Objects['bar'].Objects['pen'].Strings['style']='dash')
      and (lRoot.Objects['styles'].Objects['dots'].Objects['pen'].Strings['style']='dot')
      and (lRoot.Objects['styles'].Objects['dashdot'].Objects['pen'].Strings['style']='dashDot')
      and (lRoot.Objects['styles'].Objects['plain'].Objects['pen'].Strings['style']='solid'),'dashes and dots');
    Check(lRoot.Objects['styles'].Objects['dots'].Objects['pen'].Strings['color']='#80808080','a line one sees through');
    Check((lRoot.Arrays['page'].Count=4) and (lRoot.Arrays['page'].Integers[1]=-297),'the page');
    Check((lRoot.Arrays['remove'].Count=1) and (lRoot.Arrays['items'].Count=2),'what goes and what comes');
    lItem:=lRoot.Arrays['items'].Objects[0];
    Check((lItem.Strings['id']='e "1"') and (lItem.Integers['z']=5) and (lItem.Strings['grips']='l r'),'an item');
    lShape:=lItem.Arrays['shapes'].Objects[0];
    Check((lShape.Strings['type']='TPolygon2D') and (lShape.Arrays['points'].Count=4)
      and (lShape.Arrays['points'].Arrays[2].Floats[0]=40.5) and (lShape.Arrays['points'].Arrays[2].Floats[1]=0),'a rectangle');
    lShape:=lItem.Arrays['shapes'].Objects[1];
    lRead:=lShape.Strings['text'];
    Check(lRead=lText,'a text with an accent, a backslash and a line end');
    Check((lShape.Integers['clippingFlags']=$825) and (lShape.Objects['font'].Integers['weight']=700),'centred and bold');
    lShape:=lRoot.Arrays['items'].Objects[1].Arrays['shapes'].Objects[0];
    Check((lShape.Strings['style']='bar') and (lShape.Strings['type']='TLine2D'),'a shape of OHSCADSys itself');
  finally
    lRoot.Free;
  end;
  // Cut off at a box, and with a box that leads somewhere
  lScene:=TOhsSceneBuilder.Create(True);
  try
    lScene.BeginItem('cut','content');
    lScene.Clip(1,2,30.5,40);
    lScene.Rect('bar',0,0,100,100);
    lScene.Clip(0,0,1,1);
    lScene.BeginItem('empty','content');
    lScene.Link(1,2,3,4.5,'https://example.com/?a="1"');
    lRoot:=GetJSON(lScene.AsText) as TJSONObject;
  finally
    lScene.Free;
  end;
  try
    with lRoot.FindPath('items[0].clip') as TJSONArray do
      Check((Count=4) and (Floats[0]=1) and (Floats[1]=2) and (Floats[2]=30.5) and (Floats[3]=40),'a clip');
    Check(lRoot.FindPath('items[0].shapes').Count=1,'a clip after the first shape is none');
    Check((lRoot.FindPath('items[1].clip')=nil) and (lRoot.FindPath('items[1].shapes').Count=0),'no clip and no shapes');
    with lRoot.FindPath('links[0].box') as TJSONArray do
      Check((Count=4) and (Floats[0]=1) and (Floats[3]=4.5),'a link''s box');
    Check(lRoot.FindPath('links[0].url').AsString='https://example.com/?a="1"','where it leads');
  finally
    lRoot.Free;
  end;
  // An item that says the same as before is left out
  lScene:=TOhsSceneBuilder.Create(False);
  try
    Check(lScene.LastItem='','no item yet');
    lScene.DropLastItem;
    for i:=1 to 3 do
    begin
      lScene.BeginItem('i'+IntToStr(i),'content');
      lScene.Rect('bar',i,0,1,1);
      lScene.EndItem;
      if i=2 then
        lRead:=lScene.LastItem;
      if i<>3 then
        lScene.DropLastItem;
    end;
    lRoot:=GetJSON(lScene.AsText) as TJSONObject;
    Check((lRoot.Arrays['items'].Count=1) and (lRoot.Arrays['items'].Objects[0].Strings['id']='i3'),'an item taken out');
    lRoot.Free;
    lRoot:=GetJSON(lRead) as TJSONObject;
    Check(lRoot.Strings['id']='i2','what an item says');
    lRoot.Free;
  finally
    lScene.Free;
  end;
  // A scene that outgrows the builder's first room
  lScene:=TOhsSceneBuilder.Create(False);
  try
    for i:=1 to 2000 do
    begin
      lScene.BeginItem('i'+IntToStr(i),'content');
      lScene.Rect('bar',i,0,1,1);
    end;
    lRoot:=GetJSON(lScene.AsText) as TJSONObject;
    Check((lRoot.Arrays['items'].Count=2000) and not lRoot.Booleans['whole'],'two thousand changes');
    lRoot.Free;
  finally
    lScene.Free;
  end;
  // Events
  lEvent:=OhsParseCanvasEvent('');
  Check(lEvent.Action=ocaNone,'no event');
  lEvent.Action:=ocaMove;
  lEvent.Item:='e1';
  lEvent.Grip:='r';
  lEvent.X:=12.5;
  lEvent.Y:=-3;
  lEvent.Button:='left';
  lEvent.Keys:=[ockShift,ockAlt];
  Check(OhsCanvasEventText(lEvent)='move'#9'e1'#9'r'#9'12.5'#9'-3'#9'left'#9'shift alt'#9,'an event as text');
  lEvent:=OhsParseCanvasEvent(OhsCanvasEventText(lEvent));
  Check((lEvent.Action=ocaMove) and (lEvent.Item='e1') and (lEvent.Grip='r') and (lEvent.X=12.5) and (lEvent.Y=-3)
    and (lEvent.Button='left') and (lEvent.Keys=[ockShift,ockAlt]) and (lEvent.Value=''),'and back');
  Check(OhsParseCanvasEvent('menu'#9#9#9'0'#9'0'#9#9#9'copy').Value='copy','an item of a menu');
  // Marks
  lMarks:=OhsParseMarks(OhsGuideMark(True,10)+OhsGuideMark(False,-2.5)+OhsSnapMark(1,2)+'nonsense'#10
    +OhsBandMark(0,0,5,-5)+OhsTextMark(3,4,'12 May'));
  Check(Length(lMarks)=5,'marks, without the line that is none');
  Check((lMarks[0].Kind=omkGuideV) and (lMarks[0].X=10) and (lMarks[1].Kind=omkGuideH) and (lMarks[1].Y=-2.5),'guides');
  Check((lMarks[3].Kind=omkBand) and (lMarks[3].Y2=-5) and (lMarks[4].Text='12 May'),'a rubber band and a text');
  // Menus
  lMenu:=OhsParseMenu(OhsMenuItem('cut','Cut',False)+OhsMenuDivider+OhsMenuItem('snap','Snap',True,True));
  Check((Length(lMenu)=3) and not lMenu[0].Enabled and (lMenu[1].Caption='') and lMenu[2].Checked
    and lMenu[2].Enabled,'a menu');
end;

procedure TestProperties;
var
  lWriter: TOhsPropertyWriter;
  lItems: TOhsProperties;
  lId, lValue: string;
begin
  lWriter:=TOhsPropertyWriter.Create;
  try
    lWriter.Group('Look');
    lWriter.List('shape','Shape','Bar',['Bar','Milestone']);
    lWriter.Colour('fill','Fill','#8FB4E3');
    lWriter.Number('size','Size',2.5);
    lWriter.Check('bold','Bold',True);
    lWriter.Text('note','Note','one'#9'two'#10'three');
    lWriter.Info('uid','Number','12');
    lItems:=OhsParseProperties(lWriter.AsText+'what'#9'x'#10);
  finally
    lWriter.Free;
  end;
  Check(Length(lItems)=7,'properties, without the line that is none: '+IntToStr(Length(lItems)));
  Check((lItems[0].Kind=opkGroup) and (lItems[0].Caption='Look'),'a group');
  Check((lItems[1].Kind=opkList) and (Length(lItems[1].Choices)=2) and (lItems[1].Choices[1]='Milestone'),'a list');
  Check((lItems[3].Value='2.5') and (lItems[4].Value='true') and (lItems[5].Value='one two three'),'values');
  Check(OhsPropertyChange(OhsPropertyChangeText('fill','#000000'),lId,lValue) and (lId='fill') and (lValue='#000000'),
    'a change');
  Check(not OhsPropertyChange('fill',lId,lValue),'no change');
end;

type
  // A host's clipboard that notes what came.
  THostClipboard = class
  public
    Formats: string;
    function Put(const aData: IOhsClipboardData): string;
    function Export(const aSource: IOhsPrintSource; aPage: Integer; const aFormat: string; aDpi: Integer;
      aTransparent: Boolean; const aFileName: string): string;
    function CopyPage(const aSource: IOhsPrintSource; aPage: Integer): string;
    procedure Problem(const aPlugin, aWhat, aWhere, aWhy, aFix: string);
  end;

  TCopyPlugin = class(TOhsPlugin)
  public
    procedure PageSize(aIndex: Integer; out aWidthMm, aHeightMm: Double);
  protected
    procedure DoInitialize; override;
  end;

procedure TCopyPlugin.DoInitialize;
begin
end;

procedure TCopyPlugin.PageSize(aIndex: Integer; out aWidthMm, aHeightMm: Double);
begin
  aWidthMm:=0;
  aHeightMm:=0;
  if aIndex=0 then
  begin
    aWidthMm:=420;
    aHeightMm:=297;
  end;
end;

function THostClipboard.Put(const aData: IOhsClipboardData): string;
var
  i, lSize: Integer;
  lData: Pointer;
begin
  Formats:='';
  for i:=0 to aData.GetFormatCount-1 do
    if aData.GetData(i,lData,lSize) then
      Formats:=Formats+OhsStr(aData.GetFormat(i))+' '+IntToStr(lSize)+';';
  Result:='';
end;

function THostClipboard.Export(const aSource: IOhsPrintSource; aPage: Integer; const aFormat: string; aDpi: Integer;
  aTransparent: Boolean; const aFileName: string): string;
begin
  Formats:=Format('%d %s %d %s',[aPage,aFormat,aDpi,aFileName]);
  if not aTransparent then
    raise Exception.Create('only transparent here');
  Result:='';
end;

function THostClipboard.CopyPage(const aSource: IOhsPrintSource; aPage: Integer): string;
begin
  Formats:='copied '+IntToStr(aPage);
  Result:='';
end;

procedure THostClipboard.Problem(const aPlugin, aWhat, aWhere, aWhy, aFix: string);
begin
  Formats:=aPlugin+'|'+aWhat+'|'+aWhere+'|'+aWhy+'|'+aFix;
end;

procedure TestClipboard;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lHost: THostClipboard;
  lPlugin: TCopyPlugin;
  lData: TOhsClipboardData;
  lKept: IOhsClipboardData;
  lSource: IOhsPrintSource;
  lPages: IOhsScenePages;
  lImage: TFPMemoryImage;
  lWriter: TFPWriterPNG;
  lStream: TMemoryStream;
  lPng, lDib: TOhsBytes;
  w, h: Double;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lHost:=THostClipboard.Create;
  try
    lPlugin:=TCopyPlugin.Create('copy.plugin','Copy','1');
    lManager.AddPlugin(lPlugin);
    lData:=TOhsClipboardData.Create;
    lKept:=lData;
    lData.Add(OHS_CLIP_PNG,[1,2,3]);
    lData.AddText(OHS_CLIP_SVG,'<svg/>');
    Check(lPlugin.PutClipboard(lKept)='the host has no clipboard','a host without a clipboard');
    lRegistry.OnClipboard:=lHost.Put;
    Check(lPlugin.PutClipboard(nil)='there is nothing to copy','nothing to copy');
    Check((lPlugin.PutClipboard(lKept)='') and (lHost.Formats='image/png 3;image/svg+xml 6;'),'copied: '+lHost.Formats);
    // A print source with scenes, and one without
    lSource:=TOhsScenePages.Create(nil,nil,lPlugin.PageSize);
    Check(Supports(lSource,IOhsScenePages,lPages) and lPages.PageSize(0,w,h) and (w=420) and (h=297),'a page''s paper');
    Check(not lPages.PageSize(1,w,h),'no second page');
    Check(lPlugin.CopyPage(lSource,0)='the host makes no pictures of pages','a host without pictures');
    lRegistry.OnExportPicture:=lHost.Export;
    lRegistry.OnCopyPage:=lHost.CopyPage;
    Check((lPlugin.ExportPicture(lSource,1,OHS_CLIP_PNG,'a.png',150,True)='')
      and (lHost.Formats='1 image/png 150 a.png'),'a page as a picture: '+lHost.Formats);
    Check(lPlugin.ExportPicture(lSource,1,OHS_CLIP_PNG,'a.png')='only transparent here','why not');
    Check((lPlugin.CopyPage(lSource,2)='') and (lHost.Formats='copied 2'),'a page copied');
    Check(lPlugin.CopyPage(nil,0)='there are no pages','no pages to copy');
    // What goes wrong in a batch run
    lRegistry.OnBatchProblem:=lHost.Problem;
    Check(lPlugin.ReportProblem('no','there','so','do') and (lHost.Formats='Copy|no|there|so|do'),
      'a problem told: '+lHost.Formats);
    lPages:=nil;
    lSource:=TOhsPrintPages.Create(nil,nil);
    Check(not Supports(lSource,IOhsScenePages),'a source of display lists has no scenes');
    lSource:=nil;
    // The bitmap that goes along with a PNG: over white, the bottom row first
    lImage:=TFPMemoryImage.Create(3,2);
    lStream:=TMemoryStream.Create;
    lWriter:=TFPWriterPNG.Create;
    lWriter.UseAlpha:=True;
    try
      lImage.Colors[0,0]:=colRed;
      lImage.Colors[1,0]:=colTransparent;
      lImage.Colors[0,1]:=colBlue;
      lImage.SaveToStream(lStream,lWriter);
      lPng:=nil;
      SetLength(lPng,lStream.Size);
      Move(lStream.Memory^,lPng[0],lStream.Size);
    finally
      lWriter.Free;
      lStream.Free;
      lImage.Free;
    end;
    lDib:=OhsDibOfPng(lPng);
    Check(Length(lDib)=40+2*12,'a bitmap of 3 by 2: '+IntToStr(Length(lDib)));
    if Length(lDib)=64 then
    begin
      Check((lDib[4]=3) and (lDib[8]=2) and (lDib[14]=24),'its size');
      Check((lDib[40]=255) and (lDib[41]=0) and (lDib[42]=0),'blue at the bottom');
      Check((lDib[52]=0) and (lDib[54]=255) and (lDib[55]=255) and (lDib[56]=255),'red, and white where nothing is');
    end;
    Check(OhsDibOfPng(OhsBytesOf([1,2,3]))=nil,'no bitmap of nonsense');
  finally
    lKept:=nil;
    lManager.Free;
    lRegistry.Free;
    lHost.Free;
  end;
end;

type
  { A plugin whose command and cells fail. }
  TFailingPlugin = class(TOhsPlugin)
  public
    procedure Run(Sender: TOhsCommand; const aContext: IOhsContext);
    function Cell(const aRow: IOhsContext; const aField: string): string;
  protected
    procedure DoInitialize; override;
  end;

  TLogCatcher = class
  public
    Lines: TStringList;
    constructor Create;
    destructor Destroy; override;
    procedure Log(const aText: string);
  end;

procedure TFailingPlugin.Run(Sender: TOhsCommand; const aContext: IOhsContext);
begin
  raise EConvertError.Create('bad number');
end;

function TFailingPlugin.Cell(const aRow: IOhsContext; const aField: string): string;
begin
  raise EZeroDivide.Create('cell fails');
end;

procedure TFailingPlugin.DoInitialize;
begin
  AddCommand('toolbar:main',TOhsCommand.Create('f.run','Fail',Run));
  AddColumn('grid:main','Failing','f.cell',60,Cell);
  Log('a note');
end;

constructor TLogCatcher.Create;
begin
  inherited Create;
  Lines:=TStringList.Create;
end;

destructor TLogCatcher.Destroy;
begin
  Lines.Free;
  inherited Destroy;
end;

procedure TLogCatcher.Log(const aText: string);
begin
  Lines.Add(aText);
end;

// What a plugin's helpers catch reaches the host's log as OHS_LOG_EXCEPTION, with where and the call
// stack, each once.
procedure TestExceptionReports;
var
  lRegistry: TOhsUIRegistry;
  lManager: TOhsPluginManager;
  lToolbar: TFakeAdapter;
  lCatcher: TLogCatcher;
  lLoaded: TOhsLoadedPlugin;
  lRow: IOhsContext;
  i, j: Integer;
begin
  lRegistry:=TOhsUIRegistry.Create;
  lManager:=TOhsPluginManager.Create(lRegistry);
  lToolbar:=TFakeAdapter.Create('toolbar');
  lCatcher:=TLogCatcher.Create;
  try
    lRegistry.OnLog:=lCatcher.Log;
    lRegistry.RegisterAdapter(lToolbar);
    lLoaded:=lManager.AddPlugin(TFailingPlugin.Create('test.failing','Failing','1'));
    Check(lLoaded<>nil,'failing plugin added');
    Check((lCatcher.Lines.Count=1) and (lCatcher.Lines[0]='[Failing] a note'),'a note is a line of its own');
    for j:=1 to 2 do
      for i:=0 to lRegistry.Count-1 do
        if (lRegistry.Items[i].Kind=ockCommand) and (lRegistry.Items[i].ReadCommand.Id='f.run') then
          lToolbar.Execute(lRegistry.Items[i]);
    Check(lCatcher.Lines.Count=2,'the same exception at the same place told once: '+IntToStr(lCatcher.Lines.Count));
    if lCatcher.Lines.Count>=2 then
    begin
      Check(Pos('[Failing] '+OHS_LOG_EXCEPTION+'EConvertError: bad number',lCatcher.Lines[1])=1,
        'class and message: '+lCatcher.Lines[1]);
      Check(Pos(OHS_LOG_WHERE+'command f.run',lCatcher.Lines[1])>0,'where');
      // Frames are names and lines with line info (-gl), otherwise addresses.
      Check(Pos(OHS_LOG_WHERE+'command f.run'+LineEnding+'  ',lCatcher.Lines[1])>0,'the plugin''s call stack');
    end;
    lRow:=TOhsContext.Create;
    for i:=0 to lRegistry.Count-1 do
      if lRegistry.Items[i].Kind=ockColumn then
      begin
        Check(lRegistry.Items[i].CellText(lRow)='','a failing cell is empty');
        lRegistry.Items[i].CellText(lRow);
      end;
    Check((lCatcher.Lines.Count=3) and (Pos(OHS_LOG_WHERE+'cell f.cell',lCatcher.Lines[2])>0),
      'a failing cell told once');
    lManager.UnloadAll;
  finally
    lManager.Free;
    lRegistry.Free;
    lToolbar.Free;
    lCatcher.Free;
  end;
end;

begin
  TestLocations;
  TestRegistry;
  TestExceptionReports;
  TestMultiGrid;
  TestData;
  TestStore;
  TestSeries;
  TestPreferences;
  TestTimersAndLevel;
  TestDrawing;
  TestPrint;
  TestScenes;
  TestProperties;
  TestClipboard;
  TestRefusal;
  if ParamCount>0 then
    TestLibraries(ParamStr(1));
  Writeln(Checks,' checks, ',Failures,' failed');
  if Failures=0 then
    Writeln('TESTS PASSED')
  else
    ExitCode:=1;
end.
