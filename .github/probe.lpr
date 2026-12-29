program Probe;

{$mode objfpc}{$H+}
{$ifdef darwin}{$modeswitch objectivec2}{$endif}

uses
  {$ifdef unix}cthreads,{$endif}
  {$ifdef darwin}CocoaInt, iosxwstr, CocoaAll, CocoaApplication,{$endif}
  Interfaces, Forms, Classes, SysUtils, ShellCtrls
  {$ifndef control},TestShellCtrls{$endif};

type
  TSlowList = class(TStringList)
  public
    LastPulse, MaxGap, Started, First: QWord;
    Pulses: Integer;
    Active: Boolean;
    function AddObject(const S: String; AObject: TObject): Integer; override;
    procedure Pulse(Data: PtrInt);
    procedure Measure;
  end;
  {$ifndef control}
  TCaseRunner = class(TTestShellCtrls)
    procedure RunOne(N: Integer);
  end;

procedure TCaseRunner.RunOne(N: Integer);
begin
  SetUp;
  try
    case N of
      1: TestBaseRefreshDuringExpansion;
      2: TestLatestPathDuringExpansion;
      3: TestDestroyWithPendingRefresh;
      4: TestRefreshDuringNextExpansion;
      5: TestNewerPathWins;
      6: TestPathRemovedBeforeDelivery;
    end;
  finally
    TearDown;
  end;
end;
  {$endif}

function TSlowList.AddObject(const S: String; AObject: TObject): Integer;
begin
  Sleep(2);
  Result := inherited AddObject(S,AObject);
  if Count = 100 then
    Application.QueueAsyncCall(@Pulse, 0);
end;

procedure TSlowList.Pulse(Data: PtrInt);
var
  Tick: QWord;
begin
  Tick := GetTickCount64;
  if Tick - LastPulse > MaxGap then MaxGap := Tick - LastPulse;
  LastPulse := Tick;
  if not Active then Exit;
  if Pulses = 0 then First := Tick - Started;
  Inc(Pulses);
end;

procedure TSlowList.Measure;
var
  Dir: String;
  Id: TGUID;
  J: Integer;
begin
  CreateGUID(Id);
  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) + GUIDToString(Id);
  if not CreateDir(Dir) then raise Exception.Create('mkdir');
  OwnsObjects := True;
  try
    for J := 1 to 201 do
      if not CreateDir(Dir + PathDelim + IntToStr(J)) then raise Exception.Create('mkdir');
    Active := True;
    Application.QueueAsyncCall(@Pulse, 0);
    Started := GetTickCount64;
    WriteLn('Slow scan started');
    Flush(Output);
    LastPulse := Started;
    TCustomShellTreeView.GetFilesInDir(Dir, '*', [otFolders], Self);
    Active := False;
    Pulse(0);
    WriteLn('entries=',Count,' ms=',LastPulse-Started,' pulses=',Pulses,' first=',First,' maxgap=',MaxGap);
    Flush(Output);
    if Count <> 201 then raise Exception.Create('wrong count');
    {$ifndef control}
    if Pulses <> 2 then raise Exception.Create('missing callbacks');
    {$endif}
  finally
    Application.RemoveAsyncCalls(Self);
    for J := 1 to 201 do RemoveDir(Dir + PathDelim + IntToStr(J));
    RemoveDir(Dir);
  end;
end;

var
  I, J: Integer;
begin
  {$ifdef darwin}
  Assign(Output,ParamStr(1));
  Rewrite(Output);
  if TCocoaApplication.sharedApplication.activationPolicy<>NSApplicationActivationPolicyProhibited then Halt(5);
  TCocoaApplication.createApplication;
  {$endif}
  try
    Application.Initialize;
    {$ifndef control}
    for I := 1 to 30 do
      for J := 1 to 6 do
        with TCaseRunner.Create do
        try
          RunOne(J);
        finally
          Free;
        end;
    WriteLn('30 passes per regression test');
    Flush(Output);
    {$endif}
    for I := 1 to 5 do
      with TSlowList.Create do
      try
        Measure;
      finally
        Free;
      end;
    WriteLn('PASS');
  except
    on E: Exception do
    begin
      WriteLn('FAIL ', E.ClassName, ' ', E.Message);
      DumpExceptionBackTrace(Output);
      Flush(Output);
      Halt(1);
    end;
  end;
  Flush(Output);
end.
