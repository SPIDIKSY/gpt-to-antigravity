<#
.SYNOPSIS
    GPT to Antigravity - Interactive Console Installer & Manager
.NOTES
    ASCII-safe UTF-8 without BOM for Windows PowerShell 5.1 (irm | iex).
.LINK
    https://github.com/SPIDIKSY/gpt-to-antigravity
#>

param(
  [switch]$Install,
  [switch]$Update,
  [switch]$Uninstall,
  [string]$Repo = $(if ($env:SWITCHER_REPO) { $env:SWITCHER_REPO } else { 'SPIDIKSY/gpt-to-antigravity' }),
  [string]$Branch = $(if ($env:SWITCHER_BRANCH) { $env:SWITCHER_BRANCH } else { 'main' }),
  [string]$Tag = $(if ($env:SWITCHER_TAG) { $env:SWITCHER_TAG } else { '' }),
  [string]$InstallDir = $(if ($env:SWITCHER_DIR) { $env:SWITCHER_DIR } else { Join-Path $env:LOCALAPPDATA 'GPT-to-Antigravity' }),
  [string]$ArchivePath,
  [string]$CommitSha,
  [string]$Lang = '',
  [switch]$NoLaunch,
  [switch]$NoColor,
  [switch]$NoPrompt
)

$ErrorActionPreference = 'Stop'

$PixelJson = @'
{"c":["38;2;150;159;223","38;2;243;245;255","38;2;90;99;157"],"s":{"12":{"h":7,"f":[[[],[[2,10424,0],[3,10495,0],[8,10495,0],[9,10311,0]],[[1,10368,0],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,0]],[[1,10424,0],[3,10368,1],[4,10468,1],[7,10468,1],[8,10304,1],[10,10311,0]],[[1,10424,0],[3,10296,1],[4,10367,1],[7,10431,1],[8,10247,1],[10,10311,0]],[[1,10264,0],[2,10406,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10356,0],[10,10243,0]],[]],[[],[[2,10424,0],[3,10495,0],[8,10495,0],[9,10311,0]],[[1,10368,0],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,0]],[[1,10424,0],[10,10311,0]],[[1,10424,0],[3,10248,1],[4,10249,1],[7,10249,1],[8,10241,1],[10,10311,0]],[[1,10264,0],[2,10406,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10356,0],[10,10243,0]],[]],[[],[[2,10424,0],[3,10495,0],[7,10424,2],[8,10495,0],[9,10311,0]],[[1,10368,0],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,0]],[[1,10424,0],[3,10368,1],[4,10468,1],[6,10368,1],[7,10468,1],[8,10304,1],[10,10311,0]],[[1,10424,0],[3,10296,1],[4,10367,1],[6,10264,1],[7,10431,1],[8,10247,1],[10,10311,0]],[[1,10264,0],[2,10407,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10364,0],[10,10243,0]],[]],[[],[[2,10424,0],[3,10495,0],[4,10310,0],[7,10424,0],[8,10495,0],[9,10310,0]],[[1,10368,2],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0]],[[1,10424,0],[2,10241,0],[3,10368,1],[4,10468,1],[6,10368,1],[7,10468,1],[9,10248,0],[10,10311,0]],[[1,10424,0],[2,10304,0],[3,10296,1],[4,10367,1],[6,10296,1],[7,10367,1],[9,10368,0],[10,10311,0]],[[1,10264,0],[2,10407,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10364,0],[10,10241,0]],[]],[[],[[2,10424,2],[3,10495,0],[4,10311,0],[7,10424,0],[8,10495,0]],[[1,10368,2],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10406,0]],[[1,10424,2],[2,10311,0],[3,10368,1],[4,10468,1],[6,10368,1],[7,10468,1],[9,10424,0]],[[1,10424,2],[2,10311,0],[3,10296,1],[4,10367,1],[6,10296,1],[7,10367,1],[9,10424,0]],[[1,10264,2],[2,10423,0],[3,10436,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10464,0],[9,10270,0]],[]],[[],[[2,10424,0],[3,10495,0],[4,10311,2],[8,10495,0],[9,10311,0]],[[1,10368,0],[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,0]],[[1,10424,0],[3,10368,1],[4,10468,1],[5,10304,1],[7,10468,1],[8,10304,1],[10,10311,0]],[[1,10424,0],[3,10296,1],[4,10367,1],[5,10243,1],[7,10431,1],[8,10247,1],[10,10311,0]],[[1,10264,0],[2,10407,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10364,0],[10,10243,0]],[]],[[],[[2,10416,0],[3,10495,0],[4,10311,0],[7,10416,0],[8,10495,0],[9,10311,0]],[[2,10364,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,2]],[[1,10424,0],[2,10241,0],[4,10468,1],[5,10304,1],[7,10468,1],[8,10304,1],[9,10248,0],[10,10311,0]],[[1,10424,0],[2,10304,0],[4,10431,1],[5,10247,1],[7,10431,1],[8,10247,1],[9,10368,0],[10,10311,0]],[[1,10248,0],[2,10407,0],[3,10432,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10432,0],[9,10364,0],[10,10243,0]],[]],[[],[[3,10495,0],[4,10311,0],[7,10424,0],[8,10495,0],[9,10311,2]],[[2,10356,0],[3,10267,0],[4,10267,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10407,0],[10,10304,2]],[[2,10311,0],[4,10468,1],[5,10304,1],[7,10468,1],[8,10304,1],[9,10424,0],[10,10311,2]],[[2,10311,0],[4,10431,1],[5,10247,1],[7,10431,1],[8,10247,1],[9,10424,0],[10,10311,2]],[[2,10291,0],[3,10436,0],[4,10432,0],[5,10432,0],[6,10432,0],[7,10432,0],[8,10464,0],[9,10366,0],[10,10243,2]],[]]]},"18":{"h":10,"f":[[[],[[4,10486,0],[5,10487,0],[6,10308,0],[11,10400,0],[12,10494,0],[13,10486,0]],[[4,10495,0],[5,10495,0],[6,10311,0],[11,10424,0],[12,10495,0],[13,10495,0]],[[2,10368,0],[3,10484,0],[4,10271,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10299,0],[14,10470,0],[15,10304,0]],[[2,10494,0],[3,10243,0],[14,10264,0],[15,10487,0]],[[2,10495,0],[5,10416,1],[6,10495,1],[7,10471,1],[10,10492,1],[11,10495,1],[12,10310,1],[15,10495,0]],[[2,10495,0],[5,10424,1],[6,10495,1],[7,10367,1],[10,10431,1],[11,10495,1],[12,10311,1],[15,10495,0]],[[2,10427,0],[3,10438,0],[14,10480,0],[15,10335,0]],[[3,10265,0],[4,10295,0],[5,10422,0],[6,10468,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10468,0],[12,10358,0],[13,10302,0],[14,10251,0]],[]],[[],[[4,10486,0],[5,10487,0],[6,10308,0],[11,10400,0],[12,10494,0],[13,10486,0]],[[4,10495,0],[5,10495,0],[6,10311,0],[11,10424,0],[12,10495,0],[13,10495,0]],[[2,10368,0],[3,10484,0],[4,10271,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10299,0],[14,10470,0],[15,10304,0]],[[2,10494,0],[3,10243,0],[14,10264,0],[15,10487,0]],[[2,10495,0],[5,10368,1],[6,10432,1],[7,10304,1],[10,10368,1],[11,10432,1],[12,10304,1],[15,10495,0]],[[2,10495,0],[5,10248,1],[6,10249,1],[7,10249,1],[10,10249,1],[11,10249,1],[12,10241,1],[15,10495,0]],[[2,10427,0],[3,10438,0],[14,10480,0],[15,10335,0]],[[3,10265,0],[4,10295,0],[5,10422,0],[6,10468,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10468,0],[12,10358,0],[13,10302,0],[14,10251,0]],[]],[[],[[3,10368,2],[4,10494,0],[5,10487,0],[6,10308,0],[11,10416,0],[12,10494,0],[13,10486,0]],[[3,10424,2],[4,10495,0],[5,10495,0],[6,10311,0],[11,10424,0],[12,10495,0],[13,10495,0]],[[2,10368,0],[3,10484,0],[4,10271,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10299,0],[14,10470,0],[15,10304,0]],[[2,10495,0],[3,10247,0],[14,10296,0],[15,10471,0]],[[2,10495,0],[5,10416,1],[6,10495,1],[7,10311,1],[10,10494,1],[11,10495,1],[12,10310,1],[15,10495,0]],[[2,10495,0],[5,10424,1],[6,10495,1],[7,10311,1],[10,10431,1],[11,10495,1],[12,10247,1],[15,10495,0]],[[2,10431,0],[3,10438,0],[14,10480,0],[15,10319,0]],[[2,10248,2],[3,10267,0],[4,10295,0],[5,10486,0],[6,10468,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10468,0],[12,10358,0],[13,10302,0],[14,10251,0]],[]],[[],[[3,10400,2],[4,10494,0],[5,10487,0],[6,10308,0],[11,10484,2],[12,10495,0],[13,10470,0]],[[3,10424,2],[4,10495,0],[5,10495,0],[6,10311,0],[11,10495,0],[12,10495,0],[13,10495,0]],[[2,10368,2],[3,10492,0],[4,10303,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10303,0],[14,10470,0]],[[2,10495,0],[3,10319,0],[14,10425,0],[15,10311,0]],[[2,10495,0],[3,10311,0],[5,10416,1],[6,10495,1],[7,10310,1],[10,10494,1],[11,10495,1],[12,10308,1],[14,10424,0],[15,10311,0]],[[2,10495,0],[3,10311,0],[5,10424,1],[6,10495,1],[7,10311,1],[10,10431,1],[11,10495,1],[12,10247,1],[14,10424,0],[15,10311,0]],[[2,10431,2],[3,10439,0],[14,10488,0],[15,10247,0]],[[2,10248,2],[3,10267,0],[4,10295,0],[5,10486,0],[6,10470,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10484,0],[12,10358,0],[13,10302,0],[14,10251,0]],[]],[[],[[3,10400,2],[4,10494,2],[5,10487,0],[6,10310,0],[11,10494,2],[12,10495,0],[13,10310,0]],[[3,10424,2],[4,10495,0],[5,10495,0],[6,10311,0],[11,10495,0],[12,10495,0],[13,10311,0]],[[2,10368,2],[3,10492,0],[4,10367,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10423,0],[14,10436,0]],[[2,10494,2],[3,10335,0],[14,10427,0],[15,10308,0]],[[2,10495,0],[3,10311,0],[5,10416,1],[6,10495,1],[7,10310,1],[10,10494,1],[11,10487,1],[14,10424,0],[15,10311,0]],[[2,10495,0],[3,10311,0],[5,10424,1],[6,10495,1],[7,10311,1],[10,10495,1],[11,10495,1],[14,10424,0],[15,10311,0]],[[2,10427,2],[3,10487,0],[4,10304,0],[13,10368,0],[14,10494,0],[15,10243,0]],[[3,10267,2],[4,10303,0],[5,10486,0],[6,10470,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10484,0],[12,10358,0],[13,10271,0],[14,10241,0]],[]],[[],[[4,10486,0],[5,10487,0],[6,10310,0],[11,10400,0],[12,10494,0],[13,10487,0],[14,10304,2]],[[4,10495,0],[5,10495,0],[6,10311,0],[11,10424,0],[12,10495,0],[13,10495,0],[14,10311,2]],[[2,10368,0],[3,10484,0],[4,10271,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10299,0],[14,10470,0],[15,10304,0]],[[2,10492,0],[3,10247,0],[14,10296,0],[15,10495,0]],[[2,10495,0],[5,10416,1],[6,10495,1],[7,10487,1],[10,10424,1],[11,10495,1],[12,10310,1],[15,10495,0]],[[2,10495,0],[5,10296,1],[6,10495,1],[7,10367,1],[10,10424,1],[11,10495,1],[12,10311,1],[15,10495,0]],[[2,10425,0],[3,10438,0],[14,10480,0],[15,10367,0]],[[3,10265,0],[4,10295,0],[5,10422,0],[6,10468,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10468,0],[12,10486,0],[13,10302,0],[14,10267,0],[15,10241,2]],[]],[[],[[4,10484,0],[5,10495,0],[6,10470,2],[11,10400,0],[12,10494,0],[13,10487,0],[14,10308,2]],[[4,10495,0],[5,10495,0],[6,10495,0],[11,10424,0],[12,10495,0],[13,10495,0],[14,10311,2]],[[3,10484,0],[4,10303,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10303,0],[14,10471,0],[15,10304,2]],[[2,10424,0],[3,10319,0],[14,10425,0],[15,10495,0]],[[2,10424,0],[3,10311,0],[5,10400,1],[6,10495,1],[7,10487,1],[10,10416,1],[11,10495,1],[12,10310,1],[14,10424,0],[15,10495,0]],[[2,10424,0],[3,10311,0],[5,10296,1],[6,10495,1],[7,10367,1],[10,10424,1],[11,10495,1],[12,10311,1],[14,10424,0],[15,10495,0]],[[2,10296,0],[3,10439,0],[14,10488,0],[15,10367,2]],[[3,10265,0],[4,10295,0],[5,10422,0],[6,10470,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10484,0],[12,10486,0],[13,10302,0],[14,10267,0],[15,10241,2]],[]],[[],[[4,10416,0],[5,10495,0],[6,10487,2],[11,10416,0],[12,10494,0],[13,10487,2],[14,10308,2]],[[4,10424,0],[5,10495,0],[6,10495,0],[11,10424,0],[12,10495,0],[13,10495,0],[14,10311,2]],[[3,10464,0],[4,10366,0],[5,10267,0],[6,10267,0],[7,10267,0],[8,10267,0],[9,10267,0],[10,10267,0],[11,10267,0],[12,10267,0],[13,10431,0],[14,10471,0],[15,10304,2]],[[2,10400,0],[3,10335,0],[14,10427,0],[15,10487,2]],[[2,10424,0],[3,10311,0],[6,10494,1],[7,10487,1],[10,10416,1],[11,10495,1],[12,10310,1],[14,10424,0],[15,10495,0]],[[2,10424,0],[3,10311,0],[6,10495,1],[7,10495,1],[10,10424,1],[11,10495,1],[12,10311,1],[14,10424,0],[15,10495,0]],[[2,10264,0],[3,10487,0],[4,10304,0],[13,10368,0],[14,10494,0],[15,10335,2]],[[3,10248,0],[4,10299,0],[5,10422,0],[6,10470,0],[7,10468,0],[8,10468,0],[9,10468,0],[10,10468,0],[11,10484,0],[12,10486,0],[13,10303,0],[14,10267,2]],[]]]}}}
'@

$PixelPlainLines = @'
   \u28a0\u28f6\u28e6\u2840      \u2880\u28f4\u28f6\u2844   
   \u28ff\u28ff\u28ff\u2847      \u28b8\u28ff\u28ff\u28ff   
   \u28ff\u28ff\u28ff\u28c7\u28c0\u28c0\u28c0\u28c0\u28c0\u28c0\u28f8\u28ff\u28ff\u28ff   
 \u2880\u28f4\u287f\u281f\u281b\u281b\u281b\u281b\u281b\u281b\u281b\u281b\u281b\u281b\u283b\u28bf\u28e6\u2840 
 \u28fe\u285f              \u28bb\u28f7 
 \u28ff   \u2880\u28e4\u28c4    \u28e0\u28e4\u2840   \u28ff 
 \u28ff   \u28ff\u28ff\u28ff\u2847  \u28b8\u28ff\u28ff\u28ff   \u28ff 
 \u28ff   \u28bf\u28ff\u28ff\u2807  \u2838\u28ff\u28ff\u287f   \u28ff 
 \u28ff\u2846   \u2809\u2809    \u2809\u2809   \u28b0\u28ff 
 \u2819\u28ff\u28e6\u28c0          \u28c0\u28f4\u28ff\u280b 
  \u2808\u2819\u281b\u283f\u283f\u283f\u283f\u283f\u283f\u283f\u283f\u283f\u283f\u281b\u280b\u2801  
'@ -split "`r?`n" | ForEach-Object { [regex]::Unescape($_) }

$UiStringsData = @'
{
  "ru": {
    "Title": "GPT to Antigravity",
    "PathLabel": "\u041f\u0443\u0442\u044c",
    "StatusLabel": "\u0421\u0442\u0430\u0442\u0443\u0441",
    "AutoStartLabel": "\u0410\u0432\u0442\u043e\u0437\u0430\u043f\u0443\u0441\u043a",
    "AutoUpdateLabel": "\u0410\u0432\u0442\u043e\u043e\u0431\u043d\u043e\u0432\u043b\u0435\u043d\u0438\u0435",
    "StateInstalled": "\u0443\u0441\u0442\u0430\u043d\u043e\u0432\u043b\u0435\u043d",
    "StateFresh": "\u043d\u0435 \u0443\u0441\u0442\u0430\u043d\u043e\u0432\u043b\u0435\u043d",
    "On": "\u0412\u041a\u041b",
    "Off": "\u0412\u042b\u041a\u041b",
    "ChooseAction": "\u0412\u044b\u0431\u0435\u0440\u0438\u0442\u0435 \u0434\u0435\u0439\u0441\u0442\u0432\u0438\u0435:",
    "ActInstall": "\u0423\u0441\u0442\u0430\u043d\u043e\u0432\u0438\u0442\u044c / \u043f\u0435\u0440\u0435\u0443\u0441\u0442\u0430\u043d\u043e\u0432\u0438\u0442\u044c",
    "ActUpdate": "\u041f\u0440\u043e\u0432\u0435\u0440\u0438\u0442\u044c \u0438 \u043e\u0431\u043d\u043e\u0432\u0438\u0442\u044c \u0441 GitHub",
    "ActToggleAutoUpdate": "\u0410\u0432\u0442\u043e\u043e\u0431\u043d\u043e\u0432\u043b\u0435\u043d\u0438\u0435",
    "ActToggleAutoStart": "\u0410\u0432\u0442\u043e\u0437\u0430\u043f\u0443\u0441\u043a Windows",
    "ActUninstall": "\u0423\u0434\u0430\u043b\u0438\u0442\u044c \u0430\u0432\u0442\u043e\u0437\u0430\u043f\u0443\u0441\u043a \u0438 \u044f\u0440\u043b\u044b\u043a",
    "ActExit": "\u0412\u044b\u0445\u043e\u0434",
    "PromptChoice": "\u0412\u0430\u0448 \u0432\u044b\u0431\u043e\u0440 [1]: ",
    "Cancelled": "[*] \u0412\u044b\u0445\u043e\u0434.",
    "CheckingUpdate": "[*] \u041f\u0440\u043e\u0432\u0435\u0440\u043a\u0430 \u043e\u0431\u043d\u043e\u0432\u043b\u0435\u043d\u0438\u0439 \u043d\u0430 GitHub...",
    "UpToDate": "[+] \u0423\u0441\u0442\u0430\u043d\u043e\u0432\u043b\u0435\u043d\u0430 \u0430\u043a\u0442\u0443\u0430\u043b\u044c\u043d\u0430\u044f \u0432\u0435\u0440\u0441\u0438\u044f ({0}).",
    "UpdateFound": "[*] \u041d\u0430\u0439\u0434\u0435\u043d\u0430 \u043d\u043e\u0432\u0430\u044f \u0432\u0435\u0440\u0441\u0438\u044f: {0} (\u0442\u0435\u043a\u0443\u0449\u0430\u044f: {1}).",
    "Downloading": "[*] \u0417\u0430\u0433\u0440\u0443\u0437\u043a\u0430 {0}...",
    "Copying": "[*] \u0420\u0430\u0441\u043f\u0430\u043a\u043e\u0432\u043a\u0430 \u0438 \u043d\u0430\u0441\u0442\u0440\u043e\u0439\u043a\u0430...",
    "DoneTitle": "GPT to Antigravity ({0}) \u0433\u043e\u0442\u043e\u0432 \u043a \u0440\u0430\u0431\u043e\u0442\u0435!",
    "DoneSafe": "  * \u041f\u0440\u043e\u0444\u0438\u043b\u0438, \u0442\u043e\u043a\u0435\u043d\u044b (runtime) \u0438 profiles.json \u0441\u043e\u0445\u0440\u0430\u043d\u0435\u043d\u044b.",
    "DoneBaseline": "  * \u041e\u0431\u044b\u0447\u043d\u044b\u0439 \u044f\u0440\u043b\u044b\u043a Antigravity \u043e\u0442\u043a\u0440\u044b\u0432\u0430\u0435\u0442 \u0441\u0442\u0430\u043d\u0434\u0430\u0440\u0442\u043d\u044b\u0439 Gemini.",
    "UninstallDone": "\u0410\u0432\u0442\u043e\u0437\u0430\u043f\u0443\u0441\u043a \u0438 \u044f\u0440\u043b\u044b\u043a \u0443\u0434\u0430\u043b\u0435\u043d\u044b. \u0414\u0430\u043d\u043d\u044b\u0435 runtime \u0441\u043e\u0445\u0440\u0430\u043d\u0435\u043d\u044b.",
    "PressAnyKey": "\u041d\u0430\u0436\u043c\u0438\u0442\u0435 \u043b\u044e\u0431\u0443\u044e \u043a\u043b\u0430\u0432\u0438\u0448\u0443 \u0434\u043b\u044f \u0432\u043e\u0437\u0432\u0440\u0430\u0442\u0430 \u0432 \u043c\u0435\u043d\u044e..."
  },
  "en": {
    "Title": "GPT to Antigravity",
    "PathLabel": "Path",
    "StatusLabel": "Status",
    "AutoStartLabel": "Autostart",
    "AutoUpdateLabel": "Auto-update",
    "StateInstalled": "installed",
    "StateFresh": "not installed",
    "On": "ON",
    "Off": "OFF",
    "ChooseAction": "Choose an action:",
    "ActInstall": "Install / Reinstall",
    "ActUpdate": "Check & Install Update",
    "ActToggleAutoUpdate": "Auto-update",
    "ActToggleAutoStart": "Windows Autostart",
    "ActUninstall": "Uninstall autostart & shortcut",
    "ActExit": "Exit",
    "PromptChoice": "Your choice [1]: ",
    "Cancelled": "[*] Cancelled.",
    "CheckingUpdate": "[*] Checking GitHub for updates...",
    "UpToDate": "[+] Already up to date ({0}).",
    "UpdateFound": "[*] New version available: {0} (current: {1}).",
    "Downloading": "[*] Downloading {0}...",
    "Copying": "[*] Extracting and configuring...",
    "DoneTitle": "GPT to Antigravity ({0}) is ready!",
    "DoneSafe": "  * Profiles, tokens (runtime) and profiles.json were preserved.",
    "DoneBaseline": "  * Regular Antigravity shortcuts open native Gemini by default.",
    "UninstallDone": "Autostart and shortcut removed. Runtime data preserved.",
    "PressAnyKey": "Press any key to return to menu..."
  }
}
'@ | ConvertFrom-Json

function Get-UiStrings([string]$Requested) {
  $code = $Requested.ToLowerInvariant()
  if (-not $code) {
    $culture = ''
    try { $culture = [System.Globalization.CultureInfo]::CurrentUICulture.Name.ToLowerInvariant() } catch { $culture = '' }
    $code = if ($culture -match '^(ru|uk|be)\b') { 'ru' } else { 'en' }
  }
  if ($UiStringsData.PSObject.Properties[$code]) { return $UiStringsData.PSObject.Properties[$code].Value }
  return $UiStringsData.en
}

function Shorten-Text([string]$s, [int]$maxLen) {
  if ($maxLen -lt 12 -or $s.Length -le $maxLen) { return $s }
  return '...' + $s.Substring($s.Length - ($maxLen - 3))
}

function Read-CurrentState([string]$Dir) {
  $installed = Test-Path -LiteralPath (Join-Path $Dir 'app\switcher.ps1') -PathType Leaf
  $verFile = Join-Path $Dir 'runtime\installed-version.txt'
  $pkgFile = Join-Path $Dir 'package.json'
  $settingsFile = Join-Path $Dir 'runtime\settings.json'
  $startupVbs = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\gpt-to-antigravity.vbs'

  $ver = ''
  if (Test-Path -LiteralPath $verFile -PathType Leaf) {
    $ver = (Get-Content -LiteralPath $verFile -Raw -Encoding UTF8).Trim()
  } elseif (Test-Path -LiteralPath $pkgFile -PathType Leaf) {
    try { $ver = 'v' + (Get-Content -LiteralPath $pkgFile -Raw -Encoding UTF8 | ConvertFrom-Json).version } catch { $ver = '' }
  }

  $autoStart = Test-Path -LiteralPath $startupVbs -PathType Leaf
  $autoUpdate = $true
  if (Test-Path -LiteralPath $settingsFile -PathType Leaf) {
    try {
      $cfg = Get-Content -LiteralPath $settingsFile -Raw -Encoding UTF8 | ConvertFrom-Json
      if ($null -ne $cfg.autoStart) { $autoStart = [bool]$cfg.autoStart }
      if ($null -ne $cfg.autoUpdate) { $autoUpdate = [bool]$cfg.autoUpdate }
    } catch {
      Write-Verbose 'Ignoring invalid settings.json.'
    }
  } elseif (-not $installed) {
    $autoStart = $true
  }

  [pscustomobject]@{
    Installed = $installed
    Version = $ver
    AutoStart = $autoStart
    AutoUpdate = $autoUpdate
  }
}

function Save-SettingsState([string]$Dir, [bool]$AutoStart, [bool]$AutoUpdate) {
  $runtimeDir = Join-Path $Dir 'runtime'
  $null = New-Item -ItemType Directory -Force -Path $runtimeDir
  $json = @{ autoStart = $AutoStart; autoUpdate = $AutoUpdate } | ConvertTo-Json -Compress
  [IO.File]::WriteAllText((Join-Path $runtimeDir 'settings.json'), $json, [Text.UTF8Encoding]::new($false))
}

function Sync-AutostartEntry([string]$Dir, [bool]$Enabled) {
  $startup = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup'
  $launcher = Join-Path $startup 'gpt-to-antigravity.vbs'
  $startPath = Join-Path $Dir 'start.ps1'
  if ($Enabled -and (Test-Path -LiteralPath $startPath -PathType Leaf)) {
    $null = New-Item -ItemType Directory -Force -Path $startup
    $vbs = 'Set shell = CreateObject("WScript.Shell")' + "`r`n" + 'shell.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""' + $startPath + '""", 0, False' + "`r`n"
    [System.IO.File]::WriteAllText($launcher, $vbs, [System.Text.Encoding]::Unicode)
  } elseif (-not $Enabled -and (Test-Path -LiteralPath $launcher -PathType Leaf)) {
    Remove-Item -LiteralPath $launcher -Force
  }
}

function Show-InteractiveMenu([string]$Dir, $State, $Msg) {
  $esc = [char]27
  $vt = $false
  try { $vt = ([bool]$env:WT_SESSION -or [bool]$Host.UI.SupportsVirtualTerminal) -and -not [Console]::IsOutputRedirected } catch { $vt = $false }
  $colored = $vt -and -not $NoColor -and -not $env:NO_COLOR
  $cols = 80; $rows = 25
  try { $cols = [Console]::WindowWidth; $rows = [Console]::WindowHeight } catch { $cols = 80; $rows = 25 }

  $pixelData = $null
  $spriteSize = 0
  if ($vt) {
    try { $pixelData = $PixelJson | ConvertFrom-Json } catch { $pixelData = $null }
    if ($pixelData) {
      if ($cols -ge 74 -and $rows -ge 18) { $spriteSize = 18 }
      elseif ($cols -ge 56 -and $rows -ge 14) { $spriteSize = 12 }
    }
  }

  $statusText = if ($State.Installed) {
    if ($State.Version) { "$($Msg.StateInstalled) ($($State.Version))" } else { $Msg.StateInstalled }
  } else { $Msg.StateFresh }
  $asText = if ($State.AutoStart) { $Msg.On } else { $Msg.Off }
  $auText = if ($State.AutoUpdate) { $Msg.On } else { $Msg.Off }

  if (-not $vt -or $spriteSize -eq 0 -or [Console]::IsInputRedirected) {
    Write-Host ''
    foreach ($pl in $PixelPlainLines) { Write-Host ('  ' + $pl) -ForegroundColor Magenta }
    Write-Host ''
    Write-Host "  $($Msg.Title)" -ForegroundColor Cyan
    Write-Host "  $($Msg.PathLabel):        $Dir" -ForegroundColor Gray
    Write-Host "  $($Msg.StatusLabel):      $statusText" -ForegroundColor Green
    Write-Host "  $($Msg.AutoStartLabel):  $asText  |  $($Msg.AutoUpdateLabel): $auText" -ForegroundColor Yellow
    Write-Host ''
    Write-Host "  $($Msg.ChooseAction)" -ForegroundColor Yellow
    Write-Host "   [1] $($Msg.ActInstall)" -ForegroundColor White
    Write-Host "   [2] $($Msg.ActUpdate)" -ForegroundColor Cyan
    Write-Host "   [3] $($Msg.ActToggleAutoUpdate): $auText" -ForegroundColor Magenta
    Write-Host "   [4] $($Msg.ActToggleAutoStart): $asText" -ForegroundColor Magenta
    Write-Host "   [5] $($Msg.ActUninstall)" -ForegroundColor Gray
    Write-Host "   [0] $($Msg.ActExit)" -ForegroundColor DarkGray
    Write-Host ''
    return (Read-Host ('  ' + $Msg.PromptChoice))
  }

  $entry = $pixelData.s.PSObject.Properties[[string]$spriteSize].Value
  $pal = $pixelData.c
  $leftCol = 3
  $topRow = 2
  $infoCol = $leftCol + $spriteSize + 3
  $maxInfoWidth = [Math]::Max(28, $cols - $infoCol - 2)
  $sep = ('-' * [Math]::Min(48, $maxInfoWidth))
  $asColor = if ($State.AutoStart) { '32' } else { '33' }
  $auColor = if ($State.AutoUpdate) { '32' } else { '33' }
  $stColor = if ($State.Installed) { '32' } else { '36' }

  $rightLines = @(
    "${esc}[1;38;2;150;159;223m$($Msg.Title)${esc}[0m"
    "${esc}[90m$sep${esc}[0m"
    "${esc}[90m$($Msg.PathLabel):${esc}[0m $(Shorten-Text $Dir ($maxInfoWidth - 8))"
    "${esc}[90m$($Msg.StatusLabel):${esc}[0m ${esc}[${stColor}m$statusText${esc}[0m"
    "${esc}[90m$($Msg.AutoStartLabel):${esc}[0m ${esc}[${asColor}m$asText${esc}[0m   ${esc}[90m|${esc}[0m   ${esc}[90m$($Msg.AutoUpdateLabel):${esc}[0m ${esc}[${auColor}m$auText${esc}[0m"
    "${esc}[90m$sep${esc}[0m"
    "${esc}[33m$($Msg.ChooseAction)${esc}[0m"
    " ${esc}[1;37m[1]${esc}[0m $($Msg.ActInstall)"
    " ${esc}[36m[2]${esc}[0m $($Msg.ActUpdate)"
    " ${esc}[35m[3]${esc}[0m $($Msg.ActToggleAutoUpdate): ${esc}[${auColor}m$auText${esc}[0m"
    " ${esc}[35m[4]${esc}[0m $($Msg.ActToggleAutoStart): ${esc}[${asColor}m$asText${esc}[0m"
    " ${esc}[37m[5]${esc}[0m $($Msg.ActUninstall)"
    " ${esc}[90m[0]${esc}[0m $($Msg.ActExit)"
  )

  $promptRow = [Math]::Max($topRow + $entry.h + 1, $topRow + $rightLines.Count + 1)
  $oldEncoding = [Console]::OutputEncoding
  $clock = [Diagnostics.Stopwatch]::StartNew()
  $lastIdx = -1
  $choice = '1'
  try {
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
    [Console]::Write("${esc}[?25l${esc}[2J${esc}[H")
    for ($r = 0; $r -lt $rightLines.Count; $r++) {
      [Console]::Write("${esc}[$($topRow + $r);${infoCol}H$($rightLines[$r])")
    }
    [Console]::Write("${esc}[$promptRow;${leftCol}H${esc}[1;37m$($Msg.PromptChoice)${esc}[0m")
    $cursorCol = $leftCol + $Msg.PromptChoice.Length

    $typed = ''
    while ($true) {
      $phase = $clock.Elapsed.TotalSeconds % 10
      $idx = 0
      if (($phase -ge 2.2 -and $phase -lt 2.4) -or ($phase -ge 7.4 -and $phase -lt 7.6)) { $idx = 1 }
      elseif ($phase -ge 3 -and $phase -lt 4.8) {
        $v = [Math]::Sin(($phase - 3) / 1.8 * [Math]::PI)
        $idx = 1 + [int][Math]::Max(1, [Math]::Ceiling($v * 3))
      } elseif ($phase -ge 5 -and $phase -lt 6.8) {
        $v = [Math]::Sin(($phase - 5) / 1.8 * [Math]::PI)
        $idx = 4 + [int][Math]::Max(1, [Math]::Ceiling($v * 3))
      }
      if ($idx -ne $lastIdx) {
        $sb = New-Object System.Text.StringBuilder
        [void]$sb.Append("${esc}[?25l")
        $frame = $entry.f[$idx]
        for ($i = 0; $i -lt $entry.h; $i++) {
          [void]$sb.Append("${esc}[$($topRow + $i);${leftCol}H${esc}[0m$(' ' * $spriteSize)")
          foreach ($cell in $frame[$i]) {
            $x = $leftCol + [int]$cell[0]
            [void]$sb.Append("${esc}[$($topRow + $i);${x}H")
            if ($colored) { [void]$sb.Append("${esc}[$($pal[[int]$cell[2]])m") }
            [void]$sb.Append([char][int]$cell[1])
          }
          [void]$sb.Append("${esc}[0m")
        }
        [void]$sb.Append("${esc}[$promptRow;$($cursorCol + $typed.Length)H${esc}[?25h")
        [Console]::Write($sb.ToString())
        $lastIdx = $idx
      }
      if ([Console]::KeyAvailable) {
        $k = [Console]::ReadKey($true)
        if ($k.Key -eq [ConsoleKey]::Enter) {
          $choice = if ($typed -ne '') { $typed } else { '1' }
          if ($choice -eq 'q' -or $choice -eq 'Q') { $choice = '0' }
          break
        }
        if ($k.Key -eq [ConsoleKey]::Escape) { $choice = '0'; break }
        if ($k.Key -eq [ConsoleKey]::Backspace) {
          $typed = ''
          [Console]::Write("${esc}[$promptRow;${cursorCol}H  ${esc}[$promptRow;${cursorCol}H")
        } elseif ($k.KeyChar -in @('0','1','2','3','4','5','q','Q')) {
          $typed = [string]$k.KeyChar
          [Console]::Write("${esc}[$promptRow;${cursorCol}H$typed ${esc}[$promptRow;$($cursorCol + 1)H")
        }
      }
      Start-Sleep -Milliseconds 80
    }
    [Console]::Write("${esc}[$($promptRow + 2);1H${esc}[0m")
  } finally {
    [Console]::Write("${esc}[?25h${esc}[0m")
    [Console]::OutputEncoding = $oldEncoding
  }
  return $choice
}

function Resolve-RemotePackage([string]$TargetRepo, [string]$TargetBranch, [string]$ForcedTag, [string]$ForcedSha) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  $selectedTag = $ForcedTag
  if (-not $selectedTag -and -not $env:SWITCHER_BRANCH) {
    try {
      $release = Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$TargetRepo/releases/latest" `
        -Headers @{ 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8
      if ($release.tag_name -and $release.tag_name -match '\A[A-Za-z0-9._-]+\z') {
        $selectedTag = [string]$release.tag_name
      }
    } catch {
      Write-Verbose "No latest release found, falling back to branch $TargetBranch."
    }
  }

  if ($selectedTag) {
    return [pscustomobject]@{
      Kind = 'release'
      Version = $selectedTag
      Sha = $ForcedSha
      Uri = "https://github.com/$TargetRepo/archive/refs/tags/$selectedTag.zip"
    }
  }

  $sha = $ForcedSha
  if (-not $sha) {
    try {
      $rawSha = (Invoke-RestMethod -UseBasicParsing -Uri "https://api.github.com/repos/$TargetRepo/commits/$TargetBranch" `
        -Headers @{ Accept = 'application/vnd.github.sha'; 'User-Agent' = 'gpt-to-antigravity' } -TimeoutSec 8).Trim()
      if ($rawSha -match '\A[0-9a-f]{40}\z') { $sha = $rawSha }
    } catch {
      Write-Warning "Could not fetch commit SHA: $($_.Exception.Message)"
    }
  }
  return [pscustomobject]@{
    Kind = 'branch'
    Version = $sha
    Sha = $sha
    Uri = "https://github.com/$TargetRepo/archive/refs/heads/$TargetBranch.zip"
  }
}

function Invoke-InstallPackage($State, $Msg, [bool]$SkipLaunch, $PreResolved = $null) {
  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
  Add-Type -AssemblyName System.IO.Compression.FileSystem

  $tempRoot = Join-Path ([IO.Path]::GetTempPath()) ('gpt-to-antigravity-' + [Guid]::NewGuid().ToString('N'))
  $downloadedArchive = $null
  $installedVersion = ''
  $resolvedSha = $CommitSha

  try {
    $null = New-Item -ItemType Directory -Force -Path $tempRoot
    $zipFile = $ArchivePath
    if (-not $zipFile) {
      if ($Repo -notmatch '\A[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+\z') { throw "Invalid repository format: $Repo" }
      $pkg = if ($PreResolved) { $PreResolved } else { Resolve-RemotePackage $Repo $Branch $Tag $CommitSha }
      $installedVersion = $pkg.Version
      if ($pkg.Sha) { $resolvedSha = $pkg.Sha }
      $downloadedArchive = Join-Path $tempRoot 'source.zip'
      Write-Host ([string]::Format($Msg.Downloading, $pkg.Uri)) -ForegroundColor Cyan
      Invoke-WebRequest -UseBasicParsing -Uri $pkg.Uri -OutFile $downloadedArchive
      $zipFile = $downloadedArchive
    }

    Write-Host $Msg.Copying -ForegroundColor Cyan
    $extractDir = Join-Path $tempRoot 'extracted'
    [IO.Compression.ZipFile]::ExtractToDirectory($zipFile, $extractDir)

    $subDirs = @(Get-ChildItem -LiteralPath $extractDir -Directory)
    $files = @(Get-ChildItem -LiteralPath $extractDir -File)
    $sourceRoot = if ($subDirs.Count -eq 1 -and $files.Count -eq 0) { $subDirs[0].FullName } else { $extractDir }

    if (-not (Test-Path -LiteralPath (Join-Path $sourceRoot 'install.ps1') -PathType Leaf)) {
      throw 'Archive does not contain install.ps1.'
    }

    $null = New-Item -ItemType Directory -Force -Path $InstallDir
    $existingProfiles = Test-Path -LiteralPath (Join-Path $InstallDir 'app\profiles.json') -PathType Leaf
    $legacyWeb = Join-Path $InstallDir 'app\web'
    if (Test-Path -LiteralPath $legacyWeb -PathType Container) {
      Remove-Item -LiteralPath $legacyWeb -Recurse -Force -ErrorAction SilentlyContinue
    }
    $legacyGoogle = Join-Path $InstallDir 'app\switcher-google.ps1'
    if (Test-Path -LiteralPath $legacyGoogle -PathType Leaf) {
      Remove-Item -LiteralPath $legacyGoogle -Force -ErrorAction SilentlyContinue
    }

    Get-ChildItem -LiteralPath $sourceRoot -Force | ForEach-Object {
      if ($_.Name -eq 'runtime') { return }
      $dest = Join-Path $InstallDir $_.Name
      if ($_.PSIsContainer) {
        Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force | ForEach-Object {
          $rel = $_.FullName.Substring($sourceRoot.Length).TrimStart('\', '/')
          if ($existingProfiles -and ($rel -ieq 'app\profiles.json' -or $rel -ieq 'app/profiles.json')) { return }
          $targetFile = Join-Path $InstallDir $rel
          $targetParent = Split-Path -Parent $targetFile
          if (-not (Test-Path -LiteralPath $targetParent -PathType Container)) {
            $null = New-Item -ItemType Directory -Force -Path $targetParent
          }
          Copy-Item -LiteralPath $_.FullName -Destination $targetFile -Force
        }
      } else {
        Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
      }
    }

    if ($installedVersion -or $resolvedSha) {
      $runtimeDir = Join-Path $InstallDir 'runtime'
      $null = New-Item -ItemType Directory -Force -Path $runtimeDir
      if ($installedVersion) {
        [IO.File]::WriteAllText((Join-Path $runtimeDir 'installed-version.txt'), $installedVersion, [Text.UTF8Encoding]::new($false))
      }
      if ($resolvedSha -match '\A[0-9a-f]{40}\z') {
        [IO.File]::WriteAllText((Join-Path $runtimeDir 'installed-commit.txt'), $resolvedSha, [Text.UTF8Encoding]::new($false))
      }
    }

    & (Join-Path $InstallDir 'install.ps1') -AutoStart $State.AutoStart -AutoUpdate $State.AutoUpdate -NoLaunch:$SkipLaunch

    $verLabel = if ($installedVersion) { $installedVersion } else { 'local' }
    Write-Host ''
    Write-Host '==========================================================' -ForegroundColor Green
    Write-Host ('  ' + [string]::Format($Msg.DoneTitle, $verLabel)) -ForegroundColor Green
    Write-Host '==========================================================' -ForegroundColor Green
    Write-Host $Msg.DoneSafe -ForegroundColor White
    Write-Host $Msg.DoneBaseline -ForegroundColor Yellow
    Write-Host ''
  } finally {
    if ($downloadedArchive -and (Test-Path -LiteralPath $downloadedArchive -PathType Leaf)) {
      Remove-Item -LiteralPath $downloadedArchive -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $tempRoot -PathType Container) {
      Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
  }
}

# --- MAIN ---
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false) } catch { $null = $null }
$msg = Get-UiStrings $Lang
$Host.UI.RawUI.WindowTitle = $msg.Title
$skipLaunch = $NoLaunch -or ($env:SWITCHER_NO_LAUNCH -eq '1')
$nonInteractive = $Install -or $Update -or $Uninstall -or $NoPrompt -or ($env:SWITCHER_NONINTERACTIVE -eq '1') -or [Console]::IsInputRedirected
$state = Read-CurrentState $InstallDir

if ($nonInteractive) {
  if ($Uninstall) {
    $localInstaller = Join-Path $InstallDir 'install.ps1'
    if (Test-Path -LiteralPath $localInstaller -PathType Leaf) {
      & $localInstaller -Uninstall
    }
    Write-Host $msg.UninstallDone -ForegroundColor Green
    return
  }
  if ($Update -and $state.Installed -and -not $ArchivePath) {
    Write-Host $msg.CheckingUpdate -ForegroundColor Cyan
    $pkg = Resolve-RemotePackage $Repo $Branch $Tag $CommitSha
    if ($pkg.Version -and $pkg.Version -eq $state.Version) {
      Write-Host ([string]::Format($msg.UpToDate, $state.Version)) -ForegroundColor Green
      return
    }
    Write-Host ([string]::Format($msg.UpdateFound, $pkg.Version, $state.Version)) -ForegroundColor Yellow
    Invoke-InstallPackage $state $msg $skipLaunch $pkg
    return
  }
  Invoke-InstallPackage $state $msg $skipLaunch
  return
}

while ($true) {
  $choice = Show-InteractiveMenu $InstallDir $state $msg
  if ($choice -eq '3') {
    $state.AutoUpdate = -not $state.AutoUpdate
    if ($state.Installed) { Save-SettingsState $InstallDir $state.AutoStart $state.AutoUpdate }
    continue
  }
  if ($choice -eq '4') {
    $state.AutoStart = -not $state.AutoStart
    if ($state.Installed) {
      Save-SettingsState $InstallDir $state.AutoStart $state.AutoUpdate
      Sync-AutostartEntry $InstallDir $state.AutoStart
    }
    continue
  }
  if ($choice -eq '5') {
    $localInstaller = Join-Path $InstallDir 'install.ps1'
    if (Test-Path -LiteralPath $localInstaller -PathType Leaf) { & $localInstaller -Uninstall }
    Write-Host $msg.UninstallDone -ForegroundColor Green
    $state = Read-CurrentState $InstallDir
    Write-Host $msg.PressAnyKey -ForegroundColor DarkGray
    $null = [Console]::ReadKey($true)
    continue
  }
  if ($choice -eq '2') {
    Write-Host $msg.CheckingUpdate -ForegroundColor Cyan
    $pkg = Resolve-RemotePackage $Repo $Branch $Tag $CommitSha
    if ($state.Installed -and $pkg.Version -and $pkg.Version -eq $state.Version) {
      Write-Host ([string]::Format($msg.UpToDate, $state.Version)) -ForegroundColor Green
      Write-Host $msg.PressAnyKey -ForegroundColor DarkGray
      $null = [Console]::ReadKey($true)
      continue
    }
    if ($state.Installed -and $pkg.Version) {
      Write-Host ([string]::Format($msg.UpdateFound, $pkg.Version, $state.Version)) -ForegroundColor Yellow
    }
    Invoke-InstallPackage $state $msg $skipLaunch $pkg
    break
  }
  if ($choice -eq '0') {
    Write-Host $msg.Cancelled -ForegroundColor Yellow
    return
  }
  Invoke-InstallPackage $state $msg $skipLaunch
  break
}
