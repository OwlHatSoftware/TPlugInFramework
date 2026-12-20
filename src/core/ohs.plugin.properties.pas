{ ohsPluginFramework - lists of properties (level 4): what a plugin hands OHS_CTRL_PROPERTIES.

  TOhsPropertyWriter writes a list for SetItems, OhsParseProperties reads one back for the host that
  shows it. OhsPropertyChange takes apart what GetText gives after OHS_EVT_CHANGE.

    lList:=TOhsPropertyWriter.Create;
    lList.Group('Look');
    lList.List('shape','Shape','Bar',['Bar','Milestone','Text']);
    lList.Colour('fill','Fill','#8FB4E3');
    lControl.SetItems(POhsChar(UTF8String(lList.AsText)));

  Texts in a list have no tabs and line ends: they become spaces. No user interface here. }
unit ohs.plugin.properties;

{$IFDEF FPC}
  {$MODE Delphi}{$H+}
{$ENDIF}

interface

uses
  SysUtils, Classes, ohs.plugin.drawing;

type
  TOhsPropertyKind = (opkGroup, opkText, opkNumber, opkList, opkColour, opkCheck, opkLabel);

  TOhsProperty = record
    Kind: TOhsPropertyKind;
    Id, Caption, Value: string;
    Choices: array of string;
  end;
  TOhsProperties = array of TOhsProperty;

  TOhsPropertyWriter = class
  private
    FText: string;
    procedure Add(aKind: TOhsPropertyKind; const aId, aCaption, aValue: string);
  public
    procedure Group(const aCaption: string);
    procedure Text(const aId, aCaption, aValue: string);
    procedure Number(const aId, aCaption: string; aValue: Double); overload;
    // aValue as it is: '' for none
    procedure Number(const aId, aCaption, aValue: string); overload;
    procedure List(const aId, aCaption, aValue: string; const aChoices: array of string);
    procedure Colour(const aId, aCaption, aValue: string);
    procedure Check(const aId, aCaption: string; aValue: Boolean);
    // A value the user only reads
    procedure Info(const aId, aCaption, aValue: string);
    property AsText: string read FText;
  end;

// Lines that cannot be read are left out
function OhsParseProperties(const aText: string): TOhsProperties;
// '<id>#9<value>'
function OhsPropertyChangeText(const aId, aValue: string): string;
function OhsPropertyChange(const aText: string; out aId, aValue: string): Boolean;

implementation

const
  cKinds: array[TOhsPropertyKind] of string = ('group','text','number','list','colour','check','label');

function Clean(const aText: string): string;
begin
  Result:=StringReplace(StringReplace(StringReplace(aText,#9,' ',[rfReplaceAll]),#13,'',[rfReplaceAll]),#10,' ',
    [rfReplaceAll]);
end;

// Takes what stands before aSeparator off aText
function Take(var aText: string; aSeparator: Char): string;
var
  i: Integer;
begin
  i:=Pos(aSeparator,aText);
  if i=0 then
  begin
    Result:=aText;
    aText:='';
  end
  else
  begin
    Result:=Copy(aText,1,i-1);
    Delete(aText,1,i);
  end;
end;

{ TOhsPropertyWriter }

procedure TOhsPropertyWriter.Add(aKind: TOhsPropertyKind; const aId, aCaption, aValue: string);
begin
  FText:=FText+cKinds[aKind]+#9+Clean(aId)+#9+Clean(aCaption)+#9+Clean(aValue)+#10;
end;

procedure TOhsPropertyWriter.Group(const aCaption: string);
begin
  FText:=FText+cKinds[opkGroup]+#9+Clean(aCaption)+#10;
end;

procedure TOhsPropertyWriter.Text(const aId, aCaption, aValue: string);
begin
  Add(opkText,aId,aCaption,aValue);
end;

procedure TOhsPropertyWriter.Number(const aId, aCaption: string; aValue: Double);
begin
  Add(opkNumber,aId,aCaption,OhsDrawNumber(aValue));
end;

procedure TOhsPropertyWriter.Number(const aId, aCaption, aValue: string);
begin
  Add(opkNumber,aId,aCaption,aValue);
end;

procedure TOhsPropertyWriter.List(const aId, aCaption, aValue: string; const aChoices: array of string);
var
  i: Integer;
  lChoices: string;
begin
  lChoices:='';
  for i:=0 to High(aChoices) do
  begin
    if i>0 then
      lChoices:=lChoices+'|';
    lChoices:=lChoices+StringReplace(Clean(aChoices[i]),'|','/',[rfReplaceAll]);
  end;
  FText:=FText+cKinds[opkList]+#9+Clean(aId)+#9+Clean(aCaption)+#9+Clean(aValue)+#9+lChoices+#10;
end;

procedure TOhsPropertyWriter.Colour(const aId, aCaption, aValue: string);
begin
  Add(opkColour,aId,aCaption,aValue);
end;

procedure TOhsPropertyWriter.Check(const aId, aCaption: string; aValue: Boolean);
begin
  if aValue then
    Add(opkCheck,aId,aCaption,'true')
  else
    Add(opkCheck,aId,aCaption,'false');
end;

procedure TOhsPropertyWriter.Info(const aId, aCaption, aValue: string);
begin
  Add(opkLabel,aId,aCaption,aValue);
end;

function ParseProperty(const aLine: string; out aProperty: TOhsProperty): Boolean;
var
  lRest, lKind: string;
  k: TOhsPropertyKind;
begin
  Result:=False;
  aProperty.Kind:=opkGroup;
  aProperty.Id:='';
  aProperty.Caption:='';
  aProperty.Value:='';
  aProperty.Choices:=nil;
  lRest:=aLine;
  lKind:=Take(lRest,#9);
  for k:=Low(TOhsPropertyKind) to High(TOhsPropertyKind) do
    if cKinds[k]=lKind then
    begin
      aProperty.Kind:=k;
      Result:=True;
    end;
  if not Result then
    Exit;
  if aProperty.Kind=opkGroup then
  begin
    aProperty.Caption:=Take(lRest,#9);
    Exit;
  end;
  aProperty.Id:=Take(lRest,#9);
  aProperty.Caption:=Take(lRest,#9);
  aProperty.Value:=Take(lRest,#9);
  Result:=aProperty.Id<>'';
  if aProperty.Kind=opkList then
    while lRest<>'' do
    begin
      SetLength(aProperty.Choices,Length(aProperty.Choices)+1);
      aProperty.Choices[High(aProperty.Choices)]:=Take(lRest,'|');
    end;
end;

function OhsParseProperties(const aText: string): TOhsProperties;
var
  lLines: TStringList;
  lProperty: TOhsProperty;
  i, n: Integer;
begin
  Result:=nil;
  n:=0;
  lLines:=TStringList.Create;
  try
    lLines.LineBreak:=#10;
    lLines.Text:=StringReplace(aText,#13,'',[rfReplaceAll]);
    SetLength(Result,lLines.Count);
    for i:=0 to lLines.Count-1 do
      if ParseProperty(lLines[i],lProperty) then
      begin
        Result[n]:=lProperty;
        Inc(n);
      end;
  finally
    lLines.Free;
  end;
  SetLength(Result,n);
end;

function OhsPropertyChangeText(const aId, aValue: string): string;
begin
  Result:=aId+#9+aValue;
end;

function OhsPropertyChange(const aText: string; out aId, aValue: string): Boolean;
var
  lRest: string;
begin
  lRest:=aText;
  Result:=Pos(#9,aText)>1;
  aId:=Take(lRest,#9);
  aValue:=lRest;
end;

end.
