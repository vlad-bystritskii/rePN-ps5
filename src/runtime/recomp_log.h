#ifndef RECOMP_LOG_H
#define RECOMP_LOG_H
/* One log file per launch in RECOMP_LOG_DIR, and optional delivery to a PC on the local network.
 * Nothing is sent unless <dir>/../log-server.txt or RECOMP_LOG_SERVER names an address ("192.168.1.5" or "192.168.1.5:18194"). */
void recomp_log_open(const char* dir);     /* sends stderr to <dir>/<time>.log */
void recomp_log_send_start(void);          /* starts the sender thread if an address is set */
void recomp_log_finish(int max_ms);        /* waits a little for the last lines to go out */
#endif
