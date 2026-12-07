#define MyAppName "小鞠世界 · 海风与星光"
#define MyAppVersion "v28"
#define MyAppExeName "XiaojuWorld.exe"
#define DistSourceDir "D:\xiaojuWorld\renewal\dist\皇家精工全图0170"

[Setup]
AppId={{84C965B1-4E3E-4CD3-BE0B-B4F5E7889A05}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppPublisher=sanhyen (Open-Source Community)
AppPublisherURL=https://github.com/sanhyen/XiaojuWorld
DefaultDirName={localappdata}\Programs\XiaojuWorld
DefaultGroupName={#MyAppName}
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=D:\xiaojuWorld\release_staging\dist_release
OutputBaseFilename=XiaojuWorld-v28-Setup
Compression=lzma2/normal
SolidCompression=no
WizardStyle=modern
LicenseFile=NOTICE.txt
UninstallDisplayIcon={app}\{#MyAppExeName}
AllowNoIcons=yes

[Languages]
Name: "chinese"; MessagesFile: "ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"

[Files]
Source: "{#DistSourceDir}\XiaojuWorld.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#DistSourceDir}\XiaojuWorld.pck"; DestDir: "{app}"; Flags: ignoreversion
Source: "override.cfg"; DestDir: "{app}"; Flags: ignoreversion
Source: "NOTICE.txt"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Parameters: "--rendering-method mobile --rendering-driver d3d12 --resolution 1600x900"; WorkingDir: "{app}"
Name: "{group}\卸载 {#MyAppName}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Parameters: "--rendering-method mobile --rendering-driver d3d12 --resolution 1600x900"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Parameters: "--rendering-method mobile --rendering-driver d3d12 --resolution 1600x900"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent
