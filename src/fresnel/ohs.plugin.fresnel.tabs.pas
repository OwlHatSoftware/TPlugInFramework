{ ohsPluginFramework - plugin panels on pages of their own.

    Tabs := TOhsTabAdapter.Create('details', DetailsPageControl);
    Registry.RegisterAdapter(Tabs);                  // location 'tab:details'

  A plugin asks for a panel at 'tab:<id>' with the page's name as the panel's caption,
  and adds controls as to any panel. The page comes after the host's own pages. The
  plugin takes it away by removing the panel (IOhsUI.Remove with the handle AddPanel
  gave); unloading the plugin does the same. }
unit ohs.plugin.fresnel.tabs;

{$mode Delphi}{$H+}
{$INTERFACES COM}

interface

uses
  Classes, SysUtils, Fresnel.Classes, Fresnel.DOM, Fresnel.Controls, Fresnel.Tabs,
  ohs.plugin.api, ohs.plugin.helpers, ohs.plugin.registry, ohs.plugin.fresnel.common,
  ohs.plugin.fresnel.panels;

const
  cOhsTabClass = 'ohs-tab';

type
  { The pages of plugin panels on a page control; 'tab:<id>'. }
  TOhsTabAdapter = class(TOhsFresnelAdapter)
  private
    FId: string;
    FPages: TPageControl;
  protected
    procedure ComponentFreed(aComponent: TComponent); override;
  public
    constructor Create(const aId: string; aPages: TPageControl);
    destructor Destroy; override;
    function Handles(const aLocation: TOhsLocation): Boolean; override;
    procedure Add(aItem: TOhsContribution); override;
    function CreatePanel(aItem: TOhsContribution): IOhsPanel; override;
    procedure Remove(aItem: TOhsContribution); override;
    // The page of a panel, for a host that tests or arranges them; nil when it is gone
    function PageOf(aHandle: Integer): TTabSheet;
    property Id: string read FId;
    property Pages: TPageControl read FPages;
  end;

implementation

{ TOhsTabAdapter }

constructor TOhsTabAdapter.Create(const aId: string; aPages: TPageControl);
begin
  inherited Create;
  FId:=aId;
  FPages:=aPages;
  Watch(FPages);
end;

destructor TOhsTabAdapter.Destroy;
begin
  // the registry takes every page away first
  inherited Destroy;
  if FPages<>nil then
    Unwatch(FPages);
end;

procedure TOhsTabAdapter.ComponentFreed(aComponent: TComponent);
begin
  if aComponent=FPages then
    FPages:=nil;
end;

function TOhsTabAdapter.Handles(const aLocation: TOhsLocation): Boolean;
begin
  Result:=(FPages<>nil) and (aLocation.Kind='tab') and SameText(aLocation.Target,FId);
end;

procedure TOhsTabAdapter.Add(aItem: TOhsContribution);
begin
  // commands and columns have no place on a page
end;

function TOhsTabAdapter.CreatePanel(aItem: TOhsContribution): IOhsPanel;
var
  lSheet: TTabSheet;
  lPanel: TOhsFresnelPanel;
begin
  Result:=nil;
  if FPages=nil then
    Exit;
  // The page is the panel: its controls go on it, and it goes with them.
  lSheet:=TTabSheet.Create(FPages.Owner);
  lSheet.Caption:=aItem.Caption;
  lSheet.AddCSSClass(cOhsTabClass);
  lSheet.AddCSSClass(cOhsPluginClass);
  lSheet.Parent:=FPages;
  lPanel:=TOhsFresnelPanel.Create(lSheet,nil,nil);
  aItem.Element:=lSheet;
  aItem.Data:=lPanel;
  Result:=lPanel;
end;

procedure TOhsTabAdapter.Remove(aItem: TOhsContribution);
var
  lPanel: TOhsFresnelPanel;
begin
  if aItem.Data is TOhsFresnelPanel then
  begin
    lPanel:=TOhsFresnelPanel(aItem.Data);
    // Off the page control now, so its tab goes at once; freed with its controls. The
    // panel knows when the page went first, with the host's window.
    if lPanel.Container<>nil then
      lPanel.Container.Parent:=nil;
    lPanel.Kill;
  end;
  aItem.Element:=nil;
  aItem.Data:=nil;
end;

function TOhsTabAdapter.PageOf(aHandle: Integer): TTabSheet;
var
  lItem: TOhsContribution;
begin
  Result:=nil;
  if Registry=nil then
    Exit;
  lItem:=Registry.Find(aHandle);
  if (lItem<>nil) and (lItem.Adapter=Self) and (lItem.Data is TOhsFresnelPanel)
    and (TOhsFresnelPanel(lItem.Data).Container is TTabSheet) then
    Result:=TTabSheet(TOhsFresnelPanel(lItem.Data).Container);
end;

end.
