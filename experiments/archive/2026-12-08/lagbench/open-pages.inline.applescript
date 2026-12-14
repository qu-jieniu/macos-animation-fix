tell application "Safari"
  make new document with properties {URL:"file:///tmp/lagbench/a.html"}
  delay 1.5
  set w to front window
  tell w to make new tab with properties {URL:"file:///tmp/lagbench/b.html"}
  delay 1
  set current tab of w to tab 1 of w
  set bounds of w to {-1060, 0, -60, 1500}
  return name of w
end tell