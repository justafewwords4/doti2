@echo off
setlocal
set "NVIM_APPNAME=nvim-wiki"
if not defined WIKI_DIR set "WIKI_DIR=%USERPROFILE%\zettelkasten"

if not exist "%WIKI_DIR%" mkdir "%WIKI_DIR%"

if "%~1"=="" (
  pushd "%WIKI_DIR%"
  nvim "%WIKI_DIR%"
  popd
) else (
  nvim %*
)
endlocal
