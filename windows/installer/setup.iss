; Inno Setup script for the Windows app. Compiled by build-windows.ps1 -Installer (needs Inno Setup 6: https://jrsoftware.org/isdl.php).
; ASCII only on purpose. Defines passed on the command line: /DAppVersion=... /DSourceDir=... /DOutputDir=...

#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\..\dist"
#endif

#define AppName "Realloss Claim"
#define AppExe "realloss_claim_app.exe"

[Setup]
; Keep this AppId fixed forever: it lets a newer setup upgrade the installed app in place.
AppId={{7B3E9A12-4C5D-4F86-9A1B-2D8E6F0C3A57}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Halona IS
DefaultDirName={autopf}\ReallossClaim
DefaultGroupName={#AppName}
DisableProgramGroupPage=yes
OutputDir={#OutputDir}
OutputBaseFilename=ReallossClaim-Setup-{#AppVersion}
Compression=lzma2
SolidCompression=yes
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
UninstallDisplayIcon={app}\{#AppExe}
WizardStyle=modern

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExe}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExe}"; Description: "Launch {#AppName}"; Flags: nowait postinstall skipifsilent
