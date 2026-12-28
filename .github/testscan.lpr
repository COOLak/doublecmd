program TestScan;
{$mode objfpc}{$H+}
uses
  cthreads, Interfaces, Forms, TestShellCtrls;
var
  Test: TTestShellCtrls;
begin
  Application.Initialize;
  Test:= TTestShellCtrls.Create;
  try
    Test.TestEnumerationDefersQueuedCalls;
    WriteLn('PASS: queued callback runs after listing 201 directories');
  finally
    Test.Free;
  end;
end.
