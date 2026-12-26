@echo off
title Joyride server
rem Runs a server that people join with this computer's address, on UDP port 27665.
rem It gets new versions by itself. Closing this window stops it.
rem Change the options at the end of the next line as you like: --help lists them all.
"%~dp0Joyride.exe" --headless -- --server %*
pause
