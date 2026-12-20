{ ohsPluginFramework - the list of properties and the tree of plugin panels (level 4).

  TOhsPropertyView is the element of OHS_CTRL_PROPERTIES: a row a property, its caption and an edit, a combo
  box, a colour field or a check box, under the captions of their groups. A list with the same rows as the one
  shown only changes the values, so the field the user is in stays. Texts and numbers are told when the user
  leaves the field or presses Enter, the others at once.
  TOhsTreeView is the element of OHS_CTRL_TREE. }
unit ohs.plugin.fresnel.properties;

{$mode Delphi}{$H+}

interface

uses
  Classes, SysUtils, Fresnel.Classes, Fresnel.DOM, Fresnel.Controls, Fresnel.Edit, Fresnel.ComboBox,
  Fresnel.Toggles, Fresnel.TreeView, Fresnel.Events, Fresnel.Keys, FCL.Events,
  ohs.plugin.properties, ohs.plugin.fresnel.common, ohs.plugin.fresnel.canvas;

type
  TOhsPropertyView = class(TDiv)
  private
    FItems: TOhsProperties;
    FRows: array of TDiv;
    FFields: array of TFresnelElement; // nil for a group
    FFilling: Boolean;
    FLastChange: string;
    FOnChange: TNotifyEvent;
    function SameRows(const aItems: TOhsProperties): Boolean;
    procedure Build(const aItems: TOhsProperties);
    function MakeField(aIndex: Integer): TFresnelElement;
    procedure ShowValue(aIndex: Integer);
    procedure Tell(aIndex: Integer; const aValue: string);
    procedure CommitText(aIndex: Integer);
    procedure FieldLeft(aEvent: TAbstractEvent);
    procedure FieldKey(aEvent: TAbstractEvent);
    procedure ListPicked(Sender: TObject);
    procedure CheckChanged(Sender: TObject);
    procedure ColourPicked(Sender: TObject);
  public
    procedure SetProperties(const aText: string);
    // '<id>#9<value>': the value of one, without telling
    procedure SetValue(const aText: string);
    // The field of a property; nil when there is none
    function FieldOf(const aId: string): TFresnelElement;
    // '<id>#9<value>' of the property changed last
    property LastChange: string read FLastChange;
    property Items: TOhsProperties read FItems;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  end;

  TOhsTreeView = class(TTreeView)
  private
    FIds: TStringList;       // of the lines
    FNodes: array of TTreeNode;
    FFilling: Boolean;
    FOnPicked: TNotifyEvent;
    procedure TreeChanged(Sender: TObject; aNode: TTreeNode);
    function GetLine: Integer;
    procedure SetLine(aValue: Integer);
    function GetPicked: string;
    procedure SetPicked(const aId: string);
  public
    constructor Create(aOwner: TComponent); override;
    destructor Destroy; override;
    // A line a node: its level, id and text apart by #9
    procedure SetLines(const aText: string);
    property Line: Integer read GetLine write SetLine;
    property PickedId: string read GetPicked write SetPicked;
    property OnPicked: TNotifyEvent read FOnPicked write FOnPicked;
  end;

const
  cOhsPropertiesClass = 'ohs-properties';
  cOhsPropertyGroupClass = 'ohs-property-group';
  cOhsPropertyRowClass = 'ohs-property-row';
  cOhsPropertyCaptionClass = 'ohs-property-caption';
  cOhsPropertyFieldClass = 'ohs-property-field';
  cOhsPropertyWrongClass = 'ohs-property-wrong';
  cOhsTreeClass = 'ohs-tree';

implementation

// A number as plugins have it, with a point or a comma typed; False for any other text but ''.
function NumberText(const aText: string; out aNumber: string): Boolean;
var
  lCode: Integer;
  lValue: Double;
begin
  aNumber:=StringReplace(Trim(aText),',','.',[]);
  if aNumber='' then
    Exit(True);
  Val(aNumber,lValue,lCode);
  Result:=lCode=0;
end;

{ TOhsPropertyView }

procedure TOhsPropertyView.SetProperties(const aText: string);
var
  lItems: TOhsProperties;
  lOld: string;
  i: Integer;
begin
  lItems:=OhsParseProperties(aText);
  if not SameRows(lItems) then
    Build(lItems)
  else
    for i:=0 to High(lItems) do
    begin
      lOld:=FItems[i].Value;
      FItems[i].Value:=lItems[i].Value;
      // What the user is typing stays when the value did not change
      if lOld<>lItems[i].Value then
        ShowValue(i);
    end;
end;

function TOhsPropertyView.SameRows(const aItems: TOhsProperties): Boolean;
var
  i, j: Integer;
begin
  Result:=Length(aItems)=Length(FItems);
  if Result then
    for i:=0 to High(aItems) do
    begin
      if (aItems[i].Kind<>FItems[i].Kind) or (aItems[i].Id<>FItems[i].Id) or (aItems[i].Caption<>FItems[i].Caption)
        or (Length(aItems[i].Choices)<>Length(FItems[i].Choices)) then
        Exit(False);
      for j:=0 to High(aItems[i].Choices) do
        if aItems[i].Choices[j]<>FItems[i].Choices[j] then
          Exit(False);
    end;
end;

procedure TOhsPropertyView.Build(const aItems: TOhsProperties);
var
  lCaption: TLabel;
  i: Integer;
begin
  for i:=High(FRows) downto 0 do
    OhsFreeElement(FRows[i]);
  FItems:=aItems;
  SetLength(FRows,Length(aItems));
  SetLength(FFields,Length(aItems));
  for i:=0 to High(aItems) do
  begin
    FRows[i]:=TDiv.Create(Owner);
    lCaption:=TLabel.Create(FRows[i]);
    lCaption.Caption:=aItems[i].Caption;
    lCaption.Parent:=FRows[i];
    FFields[i]:=nil;
    if aItems[i].Kind=opkGroup then
      FRows[i].AddCSSClass(cOhsPropertyGroupClass)
    else
    begin
      FRows[i].AddCSSClass(cOhsPropertyRowClass);
      lCaption.AddCSSClass(cOhsPropertyCaptionClass);
      FFields[i]:=MakeField(i);
      FFields[i].Tag:=i;
      FFields[i].AddCSSClass(cOhsPropertyFieldClass);
      FFields[i].Parent:=FRows[i];
      ShowValue(i);
    end;
    FRows[i].Parent:=Self;
  end;
end;

function TOhsPropertyView.MakeField(aIndex: Integer): TFresnelElement;
var
  lCombo: TComboBox;
  lColour: TOhsColourView;
  lCheck: TCheckBox;
  i: Integer;
begin
  case FItems[aIndex].Kind of
    opkList:
      begin
        lCombo:=TComboBox.Create(FRows[aIndex]);
        for i:=0 to High(FItems[aIndex].Choices) do
          lCombo.Items.Add(FItems[aIndex].Choices[i]);
        lCombo.OnChange:=ListPicked;
        Result:=lCombo;
      end;
    opkColour:
      begin
        lColour:=OhsColourClass.Create(FRows[aIndex]);
        lColour.OnChange:=ColourPicked;
        Result:=lColour;
      end;
    opkCheck:
      begin
        lCheck:=TCheckBox.Create(FRows[aIndex]);
        lCheck.OnChange:=CheckChanged;
        Result:=lCheck;
      end;
    opkLabel:
      Result:=TLabel.Create(FRows[aIndex]);
  else
    Result:=TEdit.Create(FRows[aIndex]);
    Result.AddEventListener(evtFocusOut,FieldLeft);
    Result.AddEventListener(evtKeyDown,FieldKey);
  end;
end;

procedure TOhsPropertyView.ShowValue(aIndex: Integer);
var
  lField: TFresnelElement;
  lValue: string;
begin
  lField:=FFields[aIndex];
  if lField=nil then
    Exit;
  lValue:=FItems[aIndex].Value;
  FFilling:=True;
  try
    if lField is TEdit then
    begin
      TEdit(lField).Value:=lValue;
      lField.RemoveCSSClass(cOhsPropertyWrongClass);
    end
    else if lField is TComboBox then
      TComboBox(lField).ItemIndex:=TComboBox(lField).Items.IndexOf(lValue)
    else if lField is TOhsColourView then
      TOhsColourView(lField).Colour:=lValue
    else if lField is TCheckBox then
      TCheckBox(lField).Checked:=lValue='true'
    else if lField is TLabel then
      TLabel(lField).Caption:=lValue;
  finally
    FFilling:=False;
  end;
end;

procedure TOhsPropertyView.Tell(aIndex: Integer; const aValue: string);
begin
  if FFilling or (aValue=FItems[aIndex].Value) then
    Exit;
  FItems[aIndex].Value:=aValue;
  FLastChange:=OhsPropertyChangeText(FItems[aIndex].Id,aValue);
  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TOhsPropertyView.CommitText(aIndex: Integer);
var
  lField: TEdit;
  lValue: string;
begin
  // A row that went, whose field still loses the focus
  if (aIndex>High(FFields)) or not (FFields[aIndex] is TEdit) then
    Exit;
  lField:=TEdit(FFields[aIndex]);
  lValue:=lField.Value;
  if (FItems[aIndex].Kind=opkNumber) and not NumberText(lField.Value,lValue) then
  begin
    lField.AddCSSClass(cOhsPropertyWrongClass);
    Exit;
  end;
  lField.RemoveCSSClass(cOhsPropertyWrongClass);
  Tell(aIndex,lValue);
end;

procedure TOhsPropertyView.FieldLeft(aEvent: TAbstractEvent);
var
  lTag: Integer;
begin
  if not (aEvent.Sender is TComponent) then
    Exit;
  lTag:=TComponent(aEvent.Sender).Tag;
  if (lTag<=High(FFields)) and (FFields[lTag]=aEvent.Sender) then
    CommitText(lTag);
end;

procedure TOhsPropertyView.FieldKey(aEvent: TAbstractEvent);
begin
  if (aEvent is TFresnelKeyEvent) and (TFresnelKeyEvent(aEvent).NumKey=TKeyCodes.Enter) then
    FieldLeft(aEvent);
end;

procedure TOhsPropertyView.ListPicked(Sender: TObject);
var
  lCombo: TComboBox;
begin
  lCombo:=TComboBox(Sender);
  if lCombo.ItemIndex>=0 then
    Tell(lCombo.Tag,lCombo.Items[lCombo.ItemIndex]);
end;

procedure TOhsPropertyView.CheckChanged(Sender: TObject);
begin
  if TCheckBox(Sender).Checked then
    Tell(TCheckBox(Sender).Tag,'true')
  else
    Tell(TCheckBox(Sender).Tag,'false');
end;

procedure TOhsPropertyView.ColourPicked(Sender: TObject);
begin
  Tell(TOhsColourView(Sender).Tag,TOhsColourView(Sender).Colour);
end;

procedure TOhsPropertyView.SetValue(const aText: string);
var
  lId, lValue: string;
  i: Integer;
begin
  if not OhsPropertyChange(aText,lId,lValue) then
    Exit;
  for i:=0 to High(FItems) do
    if (FItems[i].Id=lId) and (FItems[i].Kind<>opkGroup) then
    begin
      FItems[i].Value:=lValue;
      ShowValue(i);
    end;
end;

function TOhsPropertyView.FieldOf(const aId: string): TFresnelElement;
var
  i: Integer;
begin
  Result:=nil;
  for i:=0 to High(FItems) do
    if FItems[i].Id=aId then
      Exit(FFields[i]);
end;

{ TOhsTreeView }

constructor TOhsTreeView.Create(aOwner: TComponent);
begin
  inherited Create(aOwner);
  FIds:=TStringList.Create;
  OnChange:=TreeChanged;
end;

destructor TOhsTreeView.Destroy;
begin
  // The tree empties itself as it goes, and tells
  FFilling:=True;
  FreeAndNil(FIds);
  inherited Destroy;
end;

procedure TOhsTreeView.SetLines(const aText: string);
var
  lLines: TStringList;
  lLine, lId, lPicked: string;
  lPath: array of TTreeNode; // the last node of each level
  lNode: TTreeNode;
  i, lLevel, lTab: Integer;
begin
  lPicked:=PickedId;
  FFilling:=True;
  lLines:=TStringList.Create;
  Items.BeginUpdate;
  try
    Items.Clear;
    FIds.Clear;
    FNodes:=nil;
    lPath:=nil;
    lLines.LineBreak:=#10;
    lLines.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
    for i:=0 to lLines.Count-1 do
    begin
      lLine:=lLines[i];
      lTab:=Pos(#9,lLine);
      if lTab=0 then
        Continue;
      lLevel:=StrToIntDef(Copy(lLine,1,lTab-1),0);
      Delete(lLine,1,lTab);
      lTab:=Pos(#9,lLine);
      if lTab=0 then
        Continue;
      lId:=Copy(lLine,1,lTab-1);
      Delete(lLine,1,lTab);
      // A level too deep goes under the last node there is
      if lLevel>Length(lPath) then
        lLevel:=Length(lPath);
      if lLevel<=0 then
      begin
        lLevel:=0;
        lNode:=Items.AddChild(nil,lLine);
      end
      else
        lNode:=Items.AddChild(lPath[lLevel-1],lLine);
      SetLength(lPath,lLevel+1);
      lPath[lLevel]:=lNode;
      FIds.Add(lId);
      SetLength(FNodes,FIds.Count);
      FNodes[FIds.Count-1]:=lNode;
    end;
  finally
    Items.EndUpdate;
    lLines.Free;
    FFilling:=False;
  end;
  if lPicked<>'' then
    PickedId:=lPicked;
end;

procedure TOhsTreeView.TreeChanged(Sender: TObject; aNode: TTreeNode);
begin
  if not FFilling and Assigned(FOnPicked) then
    FOnPicked(Self);
end;

function TOhsTreeView.GetLine: Integer;
var
  i: Integer;
begin
  Result:=-1;
  if Selected<>nil then
    for i:=0 to High(FNodes) do
      if FNodes[i]=Selected then
        Exit(i);
end;

procedure TOhsTreeView.SetLine(aValue: Integer);
var
  lParent: TTreeNode;
begin
  FFilling:=True;
  try
    if (aValue<0) or (aValue>High(FNodes)) then
      Selected:=nil
    else
    begin
      // So that the user sees it
      lParent:=FNodes[aValue].Parent;
      while lParent<>nil do
      begin
        lParent.Expanded:=True;
        lParent:=lParent.Parent;
      end;
      Selected:=FNodes[aValue];
    end;
  finally
    FFilling:=False;
  end;
end;

function TOhsTreeView.GetPicked: string;
var
  lLine: Integer;
begin
  lLine:=Line;
  if lLine<0 then
    Result:=''
  else
    Result:=FIds[lLine];
end;

procedure TOhsTreeView.SetPicked(const aId: string);
begin
  Line:=FIds.IndexOf(aId);
end;

end.
