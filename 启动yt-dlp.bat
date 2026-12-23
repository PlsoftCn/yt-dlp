@echo off
chcp 65001 >nul
title yt-dlp
setlocal

rem 全部路径相对本脚本推导，不写死盘符
pushd "%~dp0"
set "SRC=%CD%"
popd

set "EXE=%SRC%\portable\yt-dlp.exe"
set "OUT=%SRC%\downloads"
if not exist "%OUT%" mkdir "%OUT%"

rem ---- 找 ffmpeg：便携目录优先，其次父目录 tools\ffmpeg\bin，最后交给 PATH ----
set "FFARG="
if exist "%SRC%\portable\ffmpeg.exe" (
  set "FFARG=--ffmpeg-location "%SRC%\portable""
) else if exist "%SRC%\..\tools\ffmpeg\bin\ffmpeg.exe" (
  set "FFARG=--ffmpeg-location "%SRC%\..\tools\ffmpeg\bin""
)

if exist "%EXE%" (
  set "RUN="%EXE%""
) else (
  where python >nul 2>nul
  if errorlevel 1 (
    echo [ERROR] 没找到 portable\yt-dlp.exe，也没有 python。
    echo         请把 yt-dlp.exe 放进 portable 目录后重试。
    pause
    exit /b 1
  )
  set "RUN=python -m yt_dlp"
)

echo ============================================
echo  yt-dlp   来源：%SRC%
echo  下载目录：%OUT%
echo  ffmpeg  ：%FFARG%
echo  粘贴链接回车即可；多个链接用空格分隔
echo  其它参数原样跟在链接后面，例如 -F 只看格式
echo  直接回车退出
echo ============================================
echo.

:loop
set "INPUT="
set /p "INPUT=链接> "
if "%INPUT%"=="" goto end
%RUN% %FFARG% --no-mtime -P "%OUT%" %INPUT%
echo.
goto loop

:end
endlocal
