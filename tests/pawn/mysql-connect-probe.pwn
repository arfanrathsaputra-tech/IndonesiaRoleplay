/*
 * Disposable MySQL R41-4 connectivity probe.
 * Compiled and executed only in CI against a throwaway database service.
 */
#include <open.mp>
#include <a_mysql>

new MySQL:g_ProbeSQL = MYSQL_INVALID_HANDLE;

forward OnProbeQuery();

main() {}

public OnGameModeInit()
{
    g_ProbeSQL = mysql_connect_file("mysql.ini");
    if (g_ProbeSQL == MYSQL_INVALID_HANDLE || mysql_errno(g_ProbeSQL) != 0)
    {
        print("[MYSQL_PROBE] FAIL: connection could not be established.");
        return 1;
    }

    print("[MYSQL_PROBE] CONNECTED: disposable database connection established.");
    if (!mysql_tquery(g_ProbeSQL, "SELECT 1 AS probe", "OnProbeQuery"))
    {
        print("[MYSQL_PROBE] FAIL: SELECT 1 dispatch failed.");
    }
    return 1;
}

public OnProbeQuery()
{
    new value;
    if (cache_num_rows() != 1 || !cache_get_value_name_int(0, "probe", value) || value != 1)
    {
        print("[MYSQL_PROBE] FAIL: SELECT 1 returned an unexpected result.");
        return 1;
    }

    print("[MYSQL_PROBE] PASS: SELECT 1 returned 1 through mysql_tquery.");
    return 1;
}

public OnGameModeExit()
{
    if (g_ProbeSQL != MYSQL_INVALID_HANDLE)
    {
        mysql_close(g_ProbeSQL);
        g_ProbeSQL = MYSQL_INVALID_HANDLE;
    }
    return 1;
}
