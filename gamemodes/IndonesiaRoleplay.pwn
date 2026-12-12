/*
 * IndonesiaRoleplay - open.mp gamemode foundation.
 * Requires the open.mp include and BlueG MySQL R41-4 include/plugin.
 * mysql_connect_file() reads mysql.ini from the server root, not scriptfiles/.
 * This is a development scaffold, not production-ready authentication.
 * Keep real database credentials out of GitHub.
 */
#include <open.mp>
#include <a_mysql>

#define MYSQL_CONFIG_FILE "mysql.ini"
#define DIALOG_REGISTER (1000)
#define DIALOG_LOGIN (1001)
#define MAX_ACCOUNT_PASSWORD (64)

new MySQL:g_SQL = MYSQL_INVALID_HANDLE;
new bool:g_LoggedIn[MAX_PLAYERS];
new g_LoginAttempts[MAX_PLAYERS];

forward OnAccountCheck(playerid);
forward OnAccountRegistered(playerid);
forward OnAccountLogin(playerid);

main() {}

public OnGameModeInit()
{
    SetGameModeText("IndonesiaRoleplay | Development");
    ShowPlayerMarkers(PLAYER_MARKERS_MODE_GLOBAL);
    ShowNameTags(true);
    UsePlayerPedAnims();

    g_SQL = mysql_connect_file(MYSQL_CONFIG_FILE);
    if (g_SQL == MYSQL_INVALID_HANDLE || mysql_errno(g_SQL) != 0)
    {
        print("[IndonesiaRoleplay] MySQL connection failed. Check mysql.ini in the server root and verify the database service.");
        return 1;
    }
    print("[IndonesiaRoleplay] MySQL connected.");
    return 1;
}

public OnGameModeExit()
{
    if (g_SQL != MYSQL_INVALID_HANDLE) mysql_close(g_SQL);
    return 1;
}

public OnPlayerConnect(playerid)
{
    g_LoggedIn[playerid] = false;
    g_LoginAttempts[playerid] = 0;
    TogglePlayerSpectating(playerid, true);

    new query[160], playerName[MAX_PLAYER_NAME];
    GetPlayerName(playerid, playerName, sizeof playerName);
    mysql_format(g_SQL, query, sizeof query,
        "SELECT id FROM accounts WHERE username = '%e' LIMIT 1", playerName);
    mysql_tquery(g_SQL, query, "OnAccountCheck", "i", playerid);
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    g_LoggedIn[playerid] = false;
    return 1;
}

public OnAccountCheck(playerid)
{
    if (!IsPlayerConnected(playerid)) return 1;

    if (cache_num_rows() > 0)
    {
        ShowPlayerDialog(playerid, DIALOG_LOGIN, DIALOG_STYLE_PASSWORD,
            "IndonesiaRoleplay - Login",
            "Akun ditemukan. Masukkan password akun Anda:", "Login", "Keluar");
    }
    else
    {
        ShowPlayerDialog(playerid, DIALOG_REGISTER, DIALOG_STYLE_PASSWORD,
            "IndonesiaRoleplay - Registrasi",
            "Akun belum terdaftar. Buat password 6-64 karakter:", "Daftar", "Keluar");
    }
    return 1;
}

public OnPlayerSpawn(playerid)
{
    if (!g_LoggedIn[playerid])
    {
        TogglePlayerSpectating(playerid, true);
        return 0;
    }
    return 1;
}

public OnPlayerCommandText(playerid, cmdtext[])
{
    if (!g_LoggedIn[playerid])
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Anda harus login terlebih dahulu.");
        return 1;
    }
    if (!strcmp(cmdtext, "/stats", true))
    {
        SendClientMessage(playerid, 0x55D6BEFF, "Sistem karakter sedang dikembangkan.");
        return 1;
    }
    return 0;
}

public OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (!response)
    {
        Kick(playerid);
        return 1;
    }

    if (dialogid == DIALOG_REGISTER)
    {
        if (strlen(inputtext) < 6 || strlen(inputtext) > MAX_ACCOUNT_PASSWORD)
        {
            ShowPlayerDialog(playerid, DIALOG_REGISTER, DIALOG_STYLE_PASSWORD,
                "IndonesiaRoleplay - Registrasi",
                "Password harus 6-64 karakter. Coba lagi:", "Daftar", "Keluar");
            return 1;
        }

        new playerName[MAX_PLAYER_NAME], passwordHash[65], query[512];
        GetPlayerName(playerid, playerName, sizeof playerName);
        SHA256_PassHash(inputtext, playerName, passwordHash, sizeof passwordHash);
        mysql_format(g_SQL, query, sizeof query,
            "INSERT INTO accounts (username, password_hash) VALUES ('%e', '%e')",
            playerName, passwordHash);
        mysql_tquery(g_SQL, query, "OnAccountRegistered", "i", playerid);
        return 1;
    }

    if (dialogid == DIALOG_LOGIN)
    {
        if (strlen(inputtext) < 1 || strlen(inputtext) > MAX_ACCOUNT_PASSWORD)
        {
            ShowPlayerDialog(playerid, DIALOG_LOGIN, DIALOG_STYLE_PASSWORD,
                "IndonesiaRoleplay - Login",
                "Password tidak valid. Masukkan kembali:", "Login", "Keluar");
            return 1;
        }

        new playerName[MAX_PLAYER_NAME], passwordHash[65], query[256];
        GetPlayerName(playerid, playerName, sizeof playerName);
        SHA256_PassHash(inputtext, playerName, passwordHash, sizeof passwordHash);
        mysql_format(g_SQL, query, sizeof query,
            "SELECT id FROM accounts WHERE username = '%e' AND password_hash = '%e' LIMIT 1",
            playerName, passwordHash);
        mysql_tquery(g_SQL, query, "OnAccountLogin", "i", playerid);
        return 1;
    }
    return 0;
}

public OnAccountRegistered(playerid)
{
    if (!IsPlayerConnected(playerid)) return 1;
    if (cache_affected_rows() > 0)
    {
        SendClientMessage(playerid, 0x2ECC71FF, "Registrasi berhasil. Silakan login.");
        ShowPlayerDialog(playerid, DIALOG_LOGIN, DIALOG_STYLE_PASSWORD,
            "IndonesiaRoleplay - Login",
            "Akun berhasil dibuat. Masukkan password:", "Login", "Keluar");
    }
    else
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Registrasi gagal. Hubungi administrator.");
        Kick(playerid);
    }
    return 1;
}

public OnAccountLogin(playerid)
{
    if (!IsPlayerConnected(playerid)) return 1;
    if (cache_num_rows() > 0)
    {
        g_LoggedIn[playerid] = true;
        TogglePlayerSpectating(playerid, false);
        SpawnPlayer(playerid);
        SendClientMessage(playerid, 0x2ECC71FF, "Login berhasil. Selamat datang di IndonesiaRoleplay.");
    }
    else
    {
        g_LoginAttempts[playerid]++;
        if (g_LoginAttempts[playerid] >= 3)
        {
            SendClientMessage(playerid, 0xE74C3CFF, "Terlalu banyak percobaan login.");
            Kick(playerid);
            return 1;
        }
        ShowPlayerDialog(playerid, DIALOG_LOGIN, DIALOG_STYLE_PASSWORD,
            "IndonesiaRoleplay - Login",
            "Password salah. Silakan coba lagi:", "Login", "Keluar");
    }
    return 1;
}
