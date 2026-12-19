/* Shim implementations for missing POSIX symbols (test-only). */
#define WIN32_LEAN_AND_MEAN
#include "unix_compat.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>

char *nl_langinfo(int item)
{
  (void)item;
  /* tree.c:137-141 only promotes CODESET to a charset when it reads UTF-8.
   * Keep this stable; console-specific charset selection is done below via
   * TREE_CHARSET, which getcharset() (color.c:307) reads first. */
  return "UTF-8";
}

/* Pick a box-drawing charset that matches the Windows console code page.
 * Runs before main(), so getcharset() sees TREE_CHARSET and tree selects the
 * right table from color.c:cstable. Without this, cmd.exe/powershell on
 * CP936 decode the UTF-8 box bytes (E2 94 9C ...) as GBK and show mojibake
 * such as "鈹溾攢鈹€".
 * Redirected/piped stdout is left on the UTF-8 default (portable byte stream).
 * An explicit TREE_CHARSET set by the user always wins. */
__attribute__((constructor))
static void tree_compat_init_charset(void)
{
  HANDLE h;
  DWORD mode;
  const char *cs = NULL;
  static char envbuf[64];

  if (getenv("TREE_CHARSET") != NULL) return;

  h = GetStdHandle(STD_OUTPUT_HANDLE);
  if (h == INVALID_HANDLE_VALUE || !GetConsoleMode(h, &mode)) return;

  switch (GetConsoleOutputCP()) {
    case 936:   cs = "GB2312";    break;  /* GBK / Simplified Chinese */
    case 932:   cs = "SHIFT_JIS"; break;  /* Japanese */
    case 949:   cs = "EUC-KR";    break;  /* Korean */
    case 950:   cs = "Big5";      break;  /* Traditional Chinese */
    case 65001: cs = "UTF-8";     break;
    default:    cs = "ISO-8859-1"; break; /* ASCII-compatible fallback */
  }
  if (cs != NULL) {
    snprintf(envbuf, sizeof(envbuf), "TREE_CHARSET=%s", cs);
    putenv(envbuf);
  }
}

struct passwd *getpwuid(uid_t uid)
{
  (void)uid;
  return NULL;   /* tree.c falls back to numeric uid */
}

struct group *getgrgid(gid_t gid)
{
  (void)gid;
  return NULL;   /* tree.c falls back to numeric gid */
}

int lstat(const char *path, struct stat *st)
{
  return stat(path, st);  /* no POSIX symlinks by default on Windows */
}

ssize_t readlink(const char *path, char *buf, size_t bufsiz)
{
  (void)path; (void)buf; (void)bufsiz;
  errno = ENOSYS;
  return -1;
}

char *realpath(const char *path, char *resolved_path)
{
  return _fullpath(resolved_path, path, 4096);
}

int gethostname(char *name, int namelen)
{
  DWORD sz = (DWORD)namelen;
  if (!GetComputerNameA(name, &sz)) return -1;
  return 0;
}
