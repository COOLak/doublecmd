program doublecmd;
{$ifdef DARWIN}{$modeswitch objectivec2}{$endif}{$define CHECK_LIFE}{$define CHECK_PATH}

{$IF DEFINED(LCLGTK3) AND NOT DEFINED(LCL_VER_499)}
{$FATAL LCLGTK3 is not production ready}
{$ENDIF}

uses
  {$IFDEF MSWINDOWS}
  uElevation,
  {$IFDEF LCLQT5}
  uDarkStyle,
  {$ENDIF}
  {$ENDIF}
  {$IFDEF UNIX}
  {$IFNDEF HEAPTRC}
  cmem,
  {$ENDIF}
  cthreads,
  {$IFDEF DARWIN}
  CocoaInt,         // enable autorelease pool
  iosxwstr,
  iosxlocale,       // base on `autorelease`
  {$ELSE}
  cwstring,
  clocale,
  {$ENDIF}
  uElevation,
  {$IFDEF LINUX}
  uAppImage,
  {$ENDIF}
  {$IFDEF LCLGTK2}
  uOverlayScrollBarFix,
  gtk2,
  Gtk2Int,
  {$ENDIF}
  {$IF DEFINED(LCLQT5) or DEFINED(LCLQT6)}
  uQtWorkaround,
  {$ENDIF}
  {$ENDIF}
  uSystem,
  Interfaces,
  uMoveConfig,
  uEarlyConfig,
  DCConvertEncoding,
  {$IF DEFINED(MSWINDOWS)}
  uLibraryPath,
  {$ENDIF}
  {$IF DEFINED(LCLWIN32) and DEFINED(DARKWIN)}
  uWin32WidgetSetDark,
  {$ENDIF}
  {$IFDEF LCLQT6}
  uQtWSControls,
  uQtWSStdCtrls,
  uQtWSMenus,
  {$IFNDEF LCL_VER_499}
  uQtWSButtons,
  {$ENDIF}
  {$ENDIF}
  {$IFDEF LCLGTK2}
  uGtk2FixCursorPos,
  {$ENDIF}
  {$IFDEF LCLGTK3}
  uGtk3WSControls,
  uGtk3WSMenus,
  {$ENDIF}
  {$IFDEF darwin}
  uDarwinApplication,
  uiCloudDriveConfig,
  {$ENDIF}
  {$IFDEF LCLWIN32}
  uDClass,
  {$ENDIF}
  LCLProc,
  Classes,
  SysUtils,
  Forms,
  LCLVersion,
  Math,
  {$IF DEFINED(NIGHTLY_BUILD)}
  un_lineinfo,
  {$ENDIF}
  uGlobsPaths,
  uGlobs,
  fHackForm,
  fMain, KASPathEdit, uFileViewWithPanels, fCopyMoveDlg, uFileView, uFile, uFileSystemFileSource, uOperationsManager, uFileSourceCopyOperation, uColumnsFileView, Controls, ComCtrls, ShellCtrls, {$ifdef DARWIN}CocoaAll, CocoaUtils,{$endif} fOptionsIcons, fOptionsFrame, uSysFolders, uThreadCoordinator,
  uAccentsUtils,
  dmHigh, dmHelpManager, dmCommonData,
  uShowMsg,
  uCryptProc,
  uPixMapManager,
  uKeyboard,
  uUniqueInstance,
  uDCVersion,
  uCmdLineParams,
  uDebug,
  uOSUtils,
  uspecialdir,
  fstartingsplash,
  ulog,
  uVariableMenuSupport,
  uLng
  {$IFDEF MSWINDOWS}
  , uMyWindows
  {$ENDIF}
  {$IFDEF UNIX}
  , uMyUnix
  {$ENDIF}
  {$IFDEF LclCocoa}
  , uCocoaModernFormConfig
  , CocoaConfig
  {$ENDIF}
  ;

{$R *.res}

{$IF DEFINED(MSWINDOWS)}
{$SETPEOPTFLAGS $140}
{$R doublecmd.manifest.rc}
{$ENDIF}

{$IFDEF HEAPTRC}
var
  LogPath: String;
{$ENDIF}

type
  TProbeTask=class
    procedure Work(const A:TObject);
    procedure HeldWork(const A:TObject);
    procedure Finish;
  end;
var
  Started,Released:LongInt;
  FinishedProbe:Boolean;
  ResizeCount:Integer;
  TestTask:TProbeTask;
procedure TProbeTask.HeldWork(const A:TObject);
var J:Integer;
begin
  InterlockedExchange(Started,1);
  for J:=1 to 10000 do begin
    if InterlockedCompareExchange(Released,0,0)<>0 then Exit;
    Sleep(1);
  end;
end;
procedure TProbeTask.Work(const A:TObject);
begin Sleep(120);end;
procedure TProbeTask.Finish;
begin FinishedProbe:=True; DCDebug('PROBE_TASK_DONE'); end;
procedure Require(ok:boolean;msg:string);
begin if not ok then raise Exception.Create(msg); end;
{$ifdef CHECK_LIFE}
procedure CheckShutdown;
var M:TBGManager; T:TBGTask; C:TComponent; J:Integer;
begin
  M:=TBGManager.Create;
  try
    C:=TComponent.Create(nil);
    FinishedProbe:=False;
    T:=TBGTask.Create(C,@TestTask.HeldWork,nil);
    T.onFinishedUI:=@TestTask.Finish;
    M.background(T);
    for J:=1 to 2000 do begin
      Application.ProcessMessages;
      if InterlockedCompareExchange(Started,0,0)=1 then Break;
      Sleep(2);
    end;
    Require(Started=1,'held worker never started');
    C.Free;
    Require(M.HasTasks and not M.TryBeginShutdown,'held task dropped early');
    InterlockedExchange(Released,1);
    for J:=1 to 2000 do begin
      Application.ProcessMessages;
      if not M.HasTasks then Break;
      Sleep(2);
    end;
    Require(not M.HasTasks and not FinishedProbe,'cancelled callback');
    DCDebug('AUDIT_HELD_OK');
    Require(M.TryBeginShutdown,'seal empty manager');
    FinishedProbe:=False;
    T:=TBGTask.Create(nil,@TestTask.Work,nil);
    T.forceCurrentThread:=True;
    T.onFinishedUI:=@TestTask.Finish;
    M.background(T);
    Require(not FinishedProbe and not M.HasTasks,'late admission');
    DCDebug('AUDIT_SEAL_OK');
  finally
    M.Free;
    TestTask.Free;
  end;
end;
{$endif}
type TTestView=class(TFileView);
procedure Probe;
var Action:TCloseAction; Dlg:TfrmCopyDlg; I:Integer; CanClose:Boolean; T:TBGTask; V:TFileView; F:TFileStream; Files:TFiles; Op:TFileSourceCopyOperation;
  procedure Drain;
  var J: Integer; Ready,Ok:Boolean;
  begin
    for J:=1 to 5000 do begin
      CheckSynchronize;
      Application.ProcessMessages;
      frmMain.LeftTabs.CloseQuery(Application,Ready);
      frmMain.RightTabs.CloseQuery(Application,Ok);
      if (J=1000) or (J=3000) then DCDebug('AUDIT_WAIT '+BoolToStr(Ready,True)+' '+BoolToStr(Ok,True)+' '+BoolToStr(BGManager.HasTasks,True));
      if Ready and Ok and not BGManager.HasTasks and (J>=80) then Break;
      Sleep(5);
    end;
    Require(J<5000,'did not settle');
  end;
  procedure Query(const Tag:String);
  begin
    CanClose:=False;
    frmMain.FormCloseQuery(frmMain,CanClose);
    DCDebug('AUDIT_'+Tag+'='+BoolToStr(CanClose,True));
  end;
  procedure CheckEdit(Edit:TKASPathEdit; const Tag:String);
  var A,B:String; Mode:Integer; Other:Boolean;
    procedure Settle;
    var K:Integer;
    begin
      for K:=1 to 1000 do begin
        Application.ProcessMessages;
        if BGManager.ProbeCount(Edit)=0 then Exit;
        Sleep(5);
      end;
      Require(False,'completion timeout');
    end;
    procedure Note(const Key, Value:String);
    begin
      DCDebug('AUDIT_'+Tag+'_'+Key+'='+Value);
    end;
  begin
    Edit.Visible:=True;
    A:=gpCfgDir+'dirA'+PathDelim;
    B:=gpCfgDir+'dirB'+PathDelim;
    Edit.ProbeInput(A+'Gr');
    Note('PENDING',IntToStr(BGManager.ProbeCount(Edit)));
    Note('VIEW',IntToStr(BGManager.ProbeCount(V)));
    Note('FORM',IntToStr(BGManager.ProbeCount(frmMain)));
    Query(Tag+'_QUIT');
    Note('AFTER_QUERY',IntToStr(BGManager.ProbeCount(Edit)));
    Require(BGManager.ProbeCount(Edit)=1, 'lookup already completed');
    {$ifdef CHECK_LIFE}
    Require(not CanClose, 'premature quit with '+Tag);
    Require(not BGManager.TryBeginShutdown, 'manager sealed while busy');
    V.CloseQuery(frmMain,Other);
    Require(Other=(Tag<>'ADDRESS'),'wrong scope: '+Tag);
    frmMain.RightTabs.View[0].CloseQuery(frmMain,Other);
    Require(Other,'unrelated panel blocked');
    {$endif}
    Settle;
    Note('FIRST',Edit.ProbeFirst);
    Require(Pos(A+'GreenApple',Edit.ProbeFirst)=1,'initial list '+Edit.ProbeFirst);
    Edit.ProbeInput(B+'Gr');
    Edit.ProbeInput(A+'Gre');
    Note('BEFORE',Edit.ProbeFirst);
    Note('QUEUED',IntToStr(BGManager.ProbeCount(Edit)));
    Settle;
    Note('INPUT',Edit.Text);
    Note('AFTER',Edit.ProbeFirst);
    {$ifdef CHECK_PATH}
    Require((Edit.Text=A+'Gre') and (Pos(A+'GreenApple',Edit.ProbeFirst)=1),'stale '+Tag);
    {$endif}
    Edit.ProbeInput(B+'Gr');
    Settle;
    Note('CONTROL_B',Edit.ProbeFirst); Require(Pos(B+'GreenBerry',Edit.ProbeFirst)=1,'settled B');
    Edit.ProbeInput(A+'Gre');
    Settle;
    Note('CONTROL_A',Edit.ProbeFirst);
    Require(Pos(A+'GreenApple',Edit.ProbeFirst)=1,'settled A');
    {$ifdef CHECK_PATH}
    for Mode:=1 to 4 do
    begin
      Edit.Visible:=True;
      Edit.ProbeInput(A+'Gre');
      Settle;
      Edit.ProbeInput(B+'Gr');
      Edit.ProbeCancel(Mode);
      Settle;
      Require(Edit.ProbeFirst='EMPTY','dismiss '+Tag+' '+IntToStr(Mode));
    end;
    Note('CANCEL','OK');
    {$endif}
    Edit.Visible:=False;
    {$ifdef DARWIN}Require(not NSApp.isActive and not frmMain.Visible,'foreground');{$endif}
  end;
begin
  Application.ProcessMessages;
  {$ifdef DARWIN}Require(not NSApp.isActive and not frmMain.Visible,'foreground');{$endif}
  gConfirmQuit:=False;
  gListFilesInThread:=True;
  Drain;
  V:=frmMain.LeftTabs.View[0];

  Drain;
  Require(ForceDirectories(gpCfgDir+'dirA'+PathDelim+'GreenApple'),'directory A');
  Require(ForceDirectories(gpCfgDir+'dirB'+PathDelim+'GreenBerry'),'directory B');
  CheckEdit(TFileViewWithPanels(V).Header.ProbeEdit,'ADDRESS');
  Dlg:=TfrmCopyDlg.Create(frmMain,cmdtCopy,V.FileSource,V.FileSource,nil);
  try
    CheckEdit(Dlg.edtDst,'COPY');
  finally
    Dlg.Free;
  end;
  Drain;
  Dlg:=TfrmCopyDlg.Create(frmMain,cmdtMove,V.FileSource,V.FileSource,nil);
  try
    CheckEdit(Dlg.edtDst,'MOVE');
  finally
    Dlg.Free;
  end;
  Drain;
  Query('IDLE');
  Require(CanClose,'idle');
  {$ifdef CHECK_LIFE}
  DCDebug('AUDIT_DRIVES_START');
  frmMain.ReloaddDrives;
  Query('DRIVE_PENDING'); Require(not CanClose,'drive');
  Drain;
  TestTask:=TProbeTask.Create;
  T:=TBGTask.Create(V,@TestTask.Work,nil);
  T.onFinishedUI:=@TestTask.Finish;
  BGManager.background(T);
  V.CloseQuery(frmMain,CanClose);
  DCDebug('AUDIT_TAB_PENDING='+BoolToStr(CanClose,True));
  Require(not CanClose,'view tab'); Query('VIEW_PENDING'); Require(not CanClose,'view quit');
  Require(not FinishedProbe,'task already ran');
  Action:=caFree;
  frmMain.frmMainClose(frmMain, Action);
  Require(Action=caNone,'late callback permitted teardown');
  DCDebug('AUDIT_CLOSE_VETO_OK');
  Drain;
  Require(FinishedProbe,'task callback');
  frmMain.LeftTabs.NewPage(V);
  Drain;
  Require(frmMain.LeftTabs.PageCount=2,'second tab');
  V.ChangePathToParent(True);
  Require(V.isLoadProcessing,'parent load');
  frmMain.RemovePage(frmMain.LeftTabs,0);
  Require(frmMain.LeftTabs.PageCount=2,'early close');
  Query('LOADING');
  Require(not CanClose,'loading');
  Require(CreateDir(gpCfgDir+'to'),'copy folder');
  F:=TFileStream.Create(gpCfgDir+'test.txt',fmCreate);
  F.WriteByte(42);
  F.Free;
  Files:=TFiles.Create(gpCfgDir);
  Files.Add(TFileSystemFileSource.CreateFileFromFile(gpCfgDir+'test.txt'));
  Op:=TFileSystemFileSource.GetFileSource.CreateCopyOperation(Files,gpCfgDir+'to'+PathDelim) as TFileSourceCopyOperation;
  Op.RenameMask:='*.*';
  OperationsManager.AddOperation(Op,False);
  Require(OperationsManager.OperationsCount=1,'copy absent');
  Require(V.isLoadProcessing,'no longer loading');
  Query('LOADING_WITH_COPY'); Require(not CanClose,'copy bypass');
  Require(V.isLoadProcessing,'no longer loading');
  for I:=1 to 1000 do begin
    Application.ProcessMessages;
    if OperationsManager.OperationsCount=0 then Break;
    Sleep(5);
  end;
  Require(FileExists(gpCfgDir+'to'+PathDelim+'test.txt'),'file not copied');
  DCDebug('AUDIT_COPY_COMPLETE');
  Drain;
  DCDebug('AUDIT_SELECTED='+V.GetActiveFileName);
  Query('RETRY');
  Require(CanClose,'retry');
  gListFilesInThread:=False;
  try
    V.SetCurrentPathInNewThread(V.CurrentPath,'test-raise');
    Require(False,'exception not raised');
  except on E:Exception do Require(E.Message='test-raise','unexpected '+E.Message); end;
  DCDebug('AUDIT_STUCK='+BoolToStr(V.isLoadProcessing,True));
  Query('AFTER_EXCEPTION'); Require(CanClose and not V.isLoadProcessing,'cleanup');
  if V.isLoadProcessing then TTestView(V).endLoadProcess;
  gListFilesInThread:=True;
  Drain;
  frmMain.RemovePage(frmMain.LeftTabs,0);
  Require(frmMain.LeftTabs.PageCount=1,'retry tab');
  V:=frmMain.LeftTabs.View[0];
  Drain;
  {$ifdef DARWIN}Require(not NSApp.isActive and not frmMain.Visible,'foreground');{$endif}
  for I:=1 to 24 do
  begin
    Dlg:=TfrmCopyDlg.Create(frmMain,cmdtCopy,V.FileSource,V.FileSource,nil);
    Dlg.edtDst.Visible:=True;
    Dlg.edtDst.ProbeInput(gpCfgDir+'dirA'+PathDelim+'Gre');
    Require(BGManager.HasTasks(Dlg),'dialog lookup absent');
    Dlg.Free;
    // It is also valid for a cancelled worker to have already finished.
  end;
  Drain;
  Require(not BGManager.HasTasks,'orphaned task');
  DCDebug('AUDIT_DIALOG_RELEASE_OK');
  Query('AFTER_DISPOSAL'); Require(CanClose,'quit after disposal');
  CheckShutdown;
  {$endif}
  DCDebug('PROBE_OK');
  DCDebug(StringOfChar('.',2048));
end;

begin
  // Initialize again
  uSystem.Initialize;

  DCDebug('Starting Double Commander');

  // Initialize random number generator
  Randomize;

  {$IF DEFINED(NIGHTLY_BUILD)}
  InitLineInfo;
  AddLineInfoPath(ExtractFileDir(ParamStr(0)));
  {$ENDIF}

  {$IFDEF HEAPTRC}
  LogPath := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) + 'logs';
  CreateDir(LogPath);
  SetHeapTraceOutput(LogPath + '/heaptrc-' + FormatDateTime('yyyy-mm-dd hh.mm.ss', Now) + '.log');
  {$ENDIF}

  {$IFDEF MSWINDOWS}
  uMyWindows.FixCommandLineToUTF8;
  {$ENDIF}

  Application.Scaled:=True;

  // Fix default BidiMode
  // see http://bugs.freepascal.org/view.php?id=22044
  Application.BidiMode:= bdLeftToRight;

  Application.Title:='Double Commander';
  Application.Initialize;
  Application.ShowMainForm:=False;
  Application.Flags:=Application.Flags+[AppNoExceptionMessages];
  {$ifdef DARWIN}if NSApp.isActive then Halt(21);{$endif}

{$IF DEFINED(DARWIN)}
  GetMacFormatSettings(DefaultFormatSettings);
  CocoaConfigGlobal.useIcon:= True;
  Application.Icon:= nil;
{$ENDIF}

  uDCVersion.InitializeVersionInfo;
  // Initializing keyboard module on GTK needs GTKProc.InitKeyboardTables
  // which is called by Application.Initialize.
  uKeyboard.InitializeKeyboard;

{$IF DEFINED(MSWINDOWS) and (DEFINED(LCLQT5) or DEFINED(DARKWIN))}
  ApplyDarkStyle;
{$ENDIF}

{$IF DEFINED(darwin)}
  TDarwinApplicationUtil.fixFormatSettings;
  TDarwinApplicationUtil.setTheme( gAppMode );
{$ENDIF}

  // Use only current directory separator
  AllowDirectorySeparators:= [DirectorySeparator];
  // Disable because we set a few of our own format settings and we don't want
  // them to be changed. There's no way currently to react to Application.IntfSettingsChange.
  // If in future we move to a Unicode RTL this could be removed.
  {$PUSH}{$WARN SYMBOL_PLATFORM OFF}
  Application.UpdateFormatSettings := False;
  {$POP}
  if Ord(DefaultFormatSettings.ThousandSeparator) > $7F then
  begin
    DefaultFormatSettings.ThousandSeparator:= ' ';
  end;
{$IF DEFINED(UNIX)}
  uMyUnix.FixFormatSettings;
{$ENDIF}
  FixDateNamesToUTF8;

  DCDebug(GetVersionInformation);
  DCDebug('This program is free software released under terms of GNU GPL 2');
  DCDebug(Copyright + LineEnding + '   and contributors (see about dialog)');

  Application.ShowMainForm:= False;
  Application.CreateForm(TfrmHackForm, frmHackForm);

  ProcessCommandLineParams; // before load paths

  if (gSplashForm) and (not CommandLineParams.NoSplash) then
  begin
    // Let's show the starting slash screen to confirm user application has been started
    Application.CreateForm(TfrmStartingSplash, frmStartingSplash);
  end;

  LoadInMemoryOurAccentLookupTableList; // Used for conversion of string to remove accents.
  LoadPaths; // before loading config
  LoadWindowsSpecialDir; // Load the list with special path. *Must* be located AFTER "LoadPaths" and BEFORE "InitGlobs"

  if InitGlobs then
  begin
    //-- NOTE: before, only IsInstanceAllowed was called, and all the magic on creation
    //         new instance or sending params to the existing server happened inside
    //         IsInstanceAllowed() function as a side effect.
    //         Functions with side effects are generally bad, so,
    //         new function was added to explicitly initialize instance.
    InitInstance;
    if IsInstanceAllowed then
    begin
      if (log_start_shutdown in gLogOptions) then logWrite(rsMsgLogProgramStart + ' (' + GetCurrentUserName + '/' + GetComputerNetName + ')');

      InitPasswordStore;
      LoadPixMapManager;
{$IF DEFINED(DARWIN)}
      TDCCocoaModernFormUtils.initConfig;
      iCloudDriveConfigUtil.load;
{$ENDIF}
      Application.CreateForm(TfrmMain, frmMain); // main form
      Application.CreateForm(TdmComData, dmComData); // common data
      Application.CreateForm(TdmHelpManager, dmHelpMgr); // help manager

      {$IF DEFINED(LCLGTK2)}
      // LCLGTK2 uses Application.MainForm as the clipboard widget, however our
      // MainForm is TfrmHackForm and it never gets realized. GTK2 doesn't
      // seem to allow a not realized widget to have clipboard ownership.
      // We switch to frmMain instead which will be realized at some point.
      GTK2WidgetSet.SetClipboardWidget(PGtkWidget(frmMain.Handle));
      {$ENDIF}

      // Hooking on QT needs the handle of the main form which is created
      // in Application.CreateForm above.
      uKeyboard.HookKeyboardLayoutChanged;

      try
        Probe;
      except
        on E:Exception do begin DumpExceptionBackTrace(StdErr); Flush(StdErr); DCDebug('PROBE_ERROR '+E.ClassName+' '+E.Message); Halt(13) end;
      end;
      {$ifndef DARWIN}frmMain.Close;{$endif}
      Application.Run;

      if not UniqueInstance.isAnotherDCRunningWhileIamTerminating then
        DeleteTempFolderDeletableAtTheEnd;

      FreeMemoryFromOurAccentLookupTableList;

      if (log_start_shutdown in gLogOptions) then logWrite(rsMsgLogProgramShutdown + ' (' + GetCurrentUserName + '/' + GetComputerNetName + ')');
    end
    else
    begin
      DCDebug('Another instance of DC is already running. Exiting.');
    end;
  end;
  uKeyboard.CleanupKeyboard;
  DCDebug('Finished Double Commander');
end.
