library hello;

{ An ohsPluginFramework plugin. The host loads it and calls OhsPluginEntry. It also shows how a plugin sold on
  its own says which product its licence is for (OhsPluginProduct): the demo host loads it regardless, a host
  that sets TOhsPluginManager.OnLicense asks first. }

{$mode Delphi}{$H+}

uses
  {$IFDEF UNIX}cthreads,{$ENDIF}
  hello.impl;

// An example product number; a real one comes from the licence server.
function OhsPluginProduct: Integer; stdcall;
begin
  Result:=900;
end;

exports
  OhsPluginEntry name 'OhsPluginEntry',
  OhsPluginProduct name 'OhsPluginProduct';

begin
end.
