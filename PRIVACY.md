# Privacy

Ember collects nothing. It has no accounts, no analytics and no crash reports, and it never makes a network request.

- **Your apps:** Ember asks the system how much processor time, energy (Mac only) and memory each running program uses. Those are the same numbers Activity Monitor and Task Manager show. They stay in memory for as long as Ember runs and are never written down.
- **Your windows:** it asks where windows are and which app they belong to, so the light and the label land on the right one. It can't see what is in them. On Windows it only checks that a window has a title, and never reads the title.
- **Your hands:** it asks how long ago you last typed, clicked or scrolled, so it doesn't interrupt. It can't see which key that was, or what you type.
- **Quitting an app:** only when you click Quit, and only the polite way: the same as ⌘Q on a Mac, or closing the app's windows on Windows.
- **On your computer:** the Mac version remembers in its own preferences (`com.yorben.Ember`) that you've seen the welcome. The Windows version keeps that in `HKEY_CURRENT_USER\Software\Ember`, and "Open when Windows starts" is one line in the usual `Run` key. The Microsoft Store version keeps the first inside its own package, so it goes away when you uninstall, and leaves starting up to Windows: you find it under Settings → Apps → Startup.
- **Links:** "Buy me a coffee" opens a page in your browser. That page has its own rules.
