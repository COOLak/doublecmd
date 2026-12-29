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
  uSysFolders,
  uGlobsPaths,
  uGlobs,
  fHackForm,
  fMain, ExtCtrls, Graphics, uDisplayFile, uFileSystemFileSource,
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

procedure TestPanelIcons;
var
  Sample: TDisplayFile;
  Normal, Actual: Graphics.TBitmap;
  Folder: TUserFolder;
  Mode, Saved: TFolderIconMode;
  Previous: Boolean;
  Excluded, Path: String;
  Changed: Integer;
  function Differs(const APath: String; Dim: Boolean = False): Boolean;
  var
    X, Y: Integer;
  begin
    Sample.FSFile.FullPath:= APath;
    Actual.Canvas.Brush.Color:= clWhite;
    Actual.Canvas.FillRect(0, 0, gIconsSize, gIconsSize);
    PixMapManager.DrawPanelIcon(frmMain.LeftTabs.View[0].FileSource, Sample,
      Actual.Canvas, 0, 0, Dim);
    for Y:= 0 to gIconsSize - 1 do
      for X:= 0 to gIconsSize - 1 do
        if Actual.Canvas.Pixels[X,Y] <> Normal.Canvas.Pixels[X,Y] then Exit(True);
    Result:= False;
  end;
begin
  Saved:= gPanelFolderIconMode;
  Previous:= gIconsExclude;
  Excluded:= gIconsExcludeDirs;
  gIconsExclude:= False;
  Sample:= TDisplayFile.Create(TFileSystemFileSource.CreateFileFromFile(ExcludeTrailingPathDelimiter(gpCfgDir)));
  if not Sample.FSFile.IsDirectory then Halt(41);
  Normal:= Graphics.TBitmap.Create;
  Actual:= Graphics.TBitmap.Create;
  Normal.SetSize(gIconsSize, gIconsSize);
  Actual.SetSize(gIconsSize, gIconsSize);
  Normal.Canvas.Brush.Color:= clWhite;
  Normal.Canvas.FillRect(0, 0, gIconsSize, gIconsSize);
  PixMapManager.DrawBitmap(Sample, Normal.Canvas, 0, 0);
  for Mode in TFolderIconMode do
  begin
    gPanelFolderIconMode:= Mode;
    PixMapManager.UpdatePanelFolderIcons(clWhite);
    Changed:= 0;
    for Folder in TUserFolder do
    begin
      Path:= GetUserFolderPath(Folder);
      if Differs(Path) then Inc(Changed);
      if Differs(IncludeTrailingPathDelimiter(gpCfgDir) + 'Projects' + PathDelim + ExtractFileName(Path)) then Halt(42);
    end;
    DCDebug('PANEL_MODE '+IntToStr(Ord(Mode))+' CHANGED '+IntToStr(Changed));
    if (Mode = timStandard) and (Changed <> 0) then Halt(43);
    if (Mode = timFluent) and (Changed <> 6) then Halt(44);
    if Differs(gpCfgDir+'..') then Halt(45);
  end;
  Path:= GetUserFolderPath(ufDownloads);
  if not Differs(Path, True) then Halt(46);
  gIconsExclude:= True;
  gIconsExcludeDirs:= Path;
  PixMapManager.UpdatePanelFolderIcons(clWhite);
  if Differs(Path) then Halt(47);
  gIconsExclude:= Previous;
  gIconsExcludeDirs:= Excluded;
  gPanelFolderIconMode:= Saved;
  PixMapManager.UpdatePanelFolderIcons(clWhite);
  Actual.Free;
  Normal.Free;
  Sample.Free;
  DCDebug('PANEL_OK');
end;

procedure TestTree;
var
  Mode: TFolderIconMode;
  Folder: TUserFolder;
  Path: String;
  Count: Integer;
begin
  for Folder in TUserFolder do
  begin
    Path:= GetUserFolderPath(Folder);
    if Path = '' then Halt(21);
    {$IFDEF LINUX}
    if Pos('Moved ', Path) = 0 then Halt(22);
    {$ENDIF}
  end;
  DCDebug('TREE_PATHS 6');
  DCDebug('TREE_PANEL ' + IntToStr(Ord(gShowIcons)));
  if gPanelFolderIconMode <> timFluent then Halt(48);
  gSeparateTree:= False;
  frmMain.UpdateShellTreeView;
  TestPanelIcons;
  gSeparateTree:= True;
  for Mode in TFolderIconMode do
  begin
    gTreeIconMode:= Mode;
    frmMain.UpdateShellTreeView;
    Count:= frmMain.ShellTreeView.Images.Count;
    DCDebug('TREE_MODE ' + IntToStr(Ord(Mode)) + ' ICONS ' + IntToStr(Count));
    if (Mode = timStandard) and (Count <> 1) then Halt(23);
    if (Mode = timSystem) and (Count < 2) then Halt(24);
    if (Mode = timFluent) and (Count <> 8) then Halt(25);
  end;
  DCDebug('TREE_OK');
end;

type
  TSmoke = class(TTimer)
  public
    Stage, Busy: Integer;
    procedure Tick(Sender: TObject);
  end;

procedure TSmoke.Tick(Sender: TObject);
begin
  Enabled:= False;
  if frmMain.LeftTabs.View[0].isLoadProcessing or frmMain.RightTabs.View[0].isLoadProcessing then
  begin
    Inc(Busy);
    if Busy > 50 then Halt(55);
    Enabled:= True;
    Exit;
  end;
  if Stage=0 then
  begin
    Inc(Stage);
    DCDebug('PANELS_IDLE');
    TestTree;
    Enabled:= True;
  end
  else
    frmMain.Close;
end;

var
  Smoke: TSmoke;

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
      Application.ProcessMessages;
      {$ENDIF}
      Smoke:= TSmoke.Create(frmMain);
      Smoke.Enabled:= False;
      Smoke.OnTimer:= @Smoke.Tick;
      Smoke.Interval:= 1000;
      Smoke.Enabled:= True;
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
