#ifndef UNIX_COMPAT_H
#define UNIX_COMPAT_H

/* Minimal POSIX compatibility shim for x86_64-w64-mingw32 (UCRT).
 * Used ONLY to empirically test whether tree v2.3.2 source can build/run
 * under Git Bash + mingw-w64. Not part of the upstream source tree. */

#include <sys/types.h>
#include <sys/stat.h>
#include <errno.h>

/* uid_t / gid_t are absent in this mingw-w64's sys/types.h */
#ifndef _UID_T_DEFINED
#define _UID_T_DEFINED
typedef unsigned int uid_t;
typedef unsigned int gid_t;
#endif

/* u_long is a BSD/POSIX type absent here */
#ifndef _U_LONG_DEFINED
#define _U_LONG_DEFINED
typedef unsigned long u_long;
#endif

/* ---- file-type / permission macros absent in mingw's sys/stat.h ---- */
#ifndef S_IFLNK
#define S_IFLNK 0xA000
#endif
#ifndef S_IFSOCK
#define S_IFSOCK 0xC000
#endif
#ifndef S_IFBLK
#define S_IFBLK 0x6000
#endif
#ifndef S_IFDOOR
#define S_IFDOOR 0xD000
#endif
#ifndef S_IFPORT
#define S_IFPORT 0xE000
#endif
#ifndef S_IRUSR
#define S_IRUSR 0400
#endif
#ifndef S_IWUSR
#define S_IWUSR 0200
#endif
#ifndef S_IXUSR
#define S_IXUSR 0100
#endif
#ifndef S_IRWXU
#define S_IRWXU 0700
#endif
#ifndef S_IRGRP
#define S_IRGRP 0040
#endif
#ifndef S_IWGRP
#define S_IWGRP 0020
#endif
#ifndef S_IRWXG
#define S_IRWXG 0070
#endif
#ifndef S_IROTH
#define S_IROTH 0004
#endif
#ifndef S_IRWXO
#define S_IRWXO 0007
#endif
#ifndef S_ISUID
#define S_ISUID 04000
#endif
#ifndef S_ISGID
#define S_ISGID 02000
#endif
#ifndef S_ISVTX
#define S_ISVTX 01000
#endif
#ifndef S_ISDIR
#define S_ISDIR(m) (((m) & S_IFMT) == S_IFDIR)
#endif
#ifndef S_ISREG
#define S_ISREG(m) (((m) & S_IFMT) == S_IFREG)
#endif

/* ---- struct passwd / struct group (pwd.h / grp.h are absent) ---- */
struct passwd {
  char *pw_name;
  char *pw_passwd;
  uid_t pw_uid;
  gid_t pw_gid;
  char *pw_gecos;
  char *pw_dir;
  char *pw_shell;
};
struct group {
  char *gr_name;
  char *gr_passwd;
  gid_t gr_gid;
  char **gr_mem;
};

/* ---- nl_langinfo / CODESET (langinfo.h is absent) ---- */
#define CODESET 0
char *nl_langinfo(int item);

/* ---- user/group lookup (no POSIX user DB on Windows) ---- */
struct passwd *getpwuid(uid_t uid);
struct group  *getgrgid(gid_t gid);

/* ---- link/path functions absent in this mingw-w64 ---- */
int lstat(const char *path, struct stat *st);
ssize_t readlink(const char *path, char *buf, size_t bufsiz);
char *realpath(const char *path, char *resolved_path);
/* gethostname: winsock.h ABI is int(char*, int) */
int gethostname(char *name, int namelen);

#endif
