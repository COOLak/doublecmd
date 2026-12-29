program doublecmd;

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
  fMain, uThreadCoordinator, uColumnsFileView,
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
  TCloseTask = class
    procedure Work(const A: TObject);
    procedure Finish;
  end;

var
  Completed: Boolean;

procedure TCloseTask.Work(const A: TObject);
begin
  Sleep(350);
end;

procedure TCloseTask.Finish;
begin
  Completed:= True;
  DCDebug('TASK_DONE');
end;

procedure CheckClose;
var
  Worker: TCloseTask;
  Task: TBGTask;
  I, Target: Integer;
  CanClose, ClosingTab: Boolean;
begin
  ClosingTab:= GetEnvironmentVariable('CHECK_CLOSE') = 'tab';
  for I:= 1 to 1000 do
  begin
    Application.ProcessMessages;
    if not (frmMain.LeftTabs.View[0].HasPendingTasks or
            frmMain.RightTabs.View[0].HasPendingTasks or
            BGManager.HasTasksFor(frmMain)) then Break;
    Sleep(5);
  end;
  if I>=1000 then Halt(35);
  Target:= 0;
  if ClosingTab then
  begin
    frmMain.LeftTabs.NewPage(frmMain.LeftTabs.View[0]);
    if frmMain.LeftTabs.PageCount <> 2 then Halt(31);
    Target:= 1;
  end;
  Worker:= TCloseTask.Create;
  if GetEnvironmentVariable('CHECK_CLOSE') = 'drive' then
    Task:= TBGTask.Create(frmMain, @Worker.Work, nil)
  else
    Task:= TBGTask.Create(frmMain.LeftTabs.View[Target], @Worker.Work, nil);
  Task.onFinishedUI:= @Worker.Finish;
  BGManager.background(Task);
  if ClosingTab then
  begin
    frmMain.RemovePage(frmMain.LeftTabs, Target);
    if frmMain.LeftTabs.PageCount <> 2 then Halt(32);
    for I:= 1 to 1000 do
    begin
      Application.ProcessMessages;
      if frmMain.LeftTabs.PageCount = 1 then Break;
      Sleep(5);
    end;
    if not Completed or (frmMain.LeftTabs.PageCount <> 1) then Halt(33);
    DCDebug('TAB_CLOSED');
    Worker.Free;
    frmMain.Close;
  end
  else
  begin
    CanClose:= True;
    frmMain.FormCloseQuery(frmMain, CanClose);
    if CanClose then Halt(34);
    DCDebug('QUIT_DEFERRED');
  end;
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

      {$IFDEF LINUX}
      frmMain.Show;
      {$ENDIF}
      Application.ProcessMessages;
      CheckClose;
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
