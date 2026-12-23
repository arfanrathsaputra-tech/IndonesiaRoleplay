/*
 * IndonesiaRoleplay - open.mp development gamemode.
 * Runtime dependencies: BlueG MySQL R41-4 and samp-bcrypt 0.4.2.
 * mysql.ini must be in the server root, beside config.json.
 *
 * Not production-ready until matching Linux plugins, DB TLS/connectivity,
 * and isolated staging authentication tests are verified.
 */
#include <open.mp>
#include <a_mysql>
#include <samp_bcrypt>

#define MYSQL_CONFIG_FILE "mysql.ini"
#define DIALOG_REGISTER (1000)
#define DIALOG_LOGIN (1001)
#define MAX_ACCOUNT_PASSWORD (64)
#define ACCOUNT_HASH_LENGTH (BCRYPT_HASH_LENGTH)
#define DB_OPERATION_NONE (0)
#define DB_OPERATION_ACCOUNT_CHECK (1)
#define DB_OPERATION_ACCOUNT_REGISTER (2)
#define DB_OPERATION_CHARACTER_LIST (3)
#define DB_OPERATION_CHARACTER_VERIFY (4)
#define DB_OPERATION_CHARACTER_CREATE (5)
#define DB_OPERATION_CHARACTER_READBACK (6)
#define DB_OPERATION_CHARACTER_STATE_LOAD (7)
#define DB_OPERATION_CHARACTER_STATE_SAVE (8)
#define DIALOG_CHARACTER_LIST (1002)
#define DIALOG_CHARACTER_CREATE (1003)
#define MAX_AUTH_QUERY_LENGTH (512)
#define CHARACTER_STATE_LOAD_TIMEOUT_MS (30000)
#define CHARACTER_STATE_SAVE_TIMEOUT_MS (30000)
#define BCRYPT_OPERATION_TIMEOUT_MS (30000)
#define BCRYPT_OPERATION_HASH (1)
#define BCRYPT_OPERATION_VERIFY (2)

new MySQL:g_SQL = MYSQL_INVALID_HANDLE;
new bool:g_LoggedIn[MAX_PLAYERS];
new g_AccountID[MAX_PLAYERS];
new g_CharacterID[MAX_PLAYERS];
new bool:g_CharacterSelected[MAX_PLAYERS];
new bool:g_CharacterSpawnReady[MAX_PLAYERS];
new bool:g_CharacterStateLoaded[MAX_PLAYERS];
new Float:g_CharacterPosX[MAX_PLAYERS];
new Float:g_CharacterPosY[MAX_PLAYERS];
new Float:g_CharacterPosZ[MAX_PLAYERS];
new Float:g_CharacterAngle[MAX_PLAYERS];
new g_CharacterInterior[MAX_PLAYERS];
new g_CharacterVirtualWorld[MAX_PLAYERS];
new g_CharacterSkin[MAX_PLAYERS];
new Float:g_CharacterHealth[MAX_PLAYERS];
new Float:g_CharacterArmor[MAX_PLAYERS];
new g_ActiveCharacterName[MAX_PLAYERS][25];
new bool:g_CharacterPending[MAX_PLAYERS];
new g_CharacterStateLoadTimer[MAX_PLAYERS];
new g_CharacterStateSaveTimer[MAX_PLAYERS];
new bool:g_CharacterStateSaveConfirmed[MAX_PLAYERS];
new bool:g_CharacterDialogOpen[MAX_PLAYERS];
new bool:g_CharacterCreateDialogOpen[MAX_PLAYERS];
new g_CharacterOperationToken[MAX_PLAYERS];
new g_CharacterListCount[MAX_PLAYERS];
new g_CharacterListRowCount[MAX_PLAYERS];
new g_CharacterPage[MAX_PLAYERS];
new bool:g_CharacterHasNextPage[MAX_PLAYERS];
new g_CharacterListIDs[MAX_PLAYERS][23];
new g_CharacterListNames[MAX_PLAYERS][20][25];
new bool:g_AuthPending[MAX_PLAYERS];
new bool:g_DatabasePending[MAX_PLAYERS];
new bool:g_DatabaseFailed[MAX_PLAYERS];
new bool:g_RegistrationAwaitingConfirmation[MAX_PLAYERS];
new g_DatabaseOperation[MAX_PLAYERS];
new g_DatabaseQuery[MAX_PLAYERS][MAX_AUTH_QUERY_LENGTH];
new g_BcryptOperation[MAX_PLAYERS];
new g_BcryptOperationToken[MAX_PLAYERS];
new g_BcryptTimeoutTimer[MAX_PLAYERS];
new g_LoginAttempts[MAX_PLAYERS];
new g_SessionToken[MAX_PLAYERS];
new g_AccountName[MAX_PLAYERS][MAX_PLAYER_NAME];
new g_StoredHash[MAX_PLAYERS][ACCOUNT_HASH_LENGTH];

forward OnAccountCheck(playerid, sessionToken);
forward OnCharacterList(playerid, sessionToken, operationToken);
forward OnCharacterVerify(playerid, sessionToken, operationToken, characterID);
forward OnCharacterCreated(playerid, sessionToken, operationToken);
forward OnCharacterReadback(playerid, sessionToken, operationToken, characterID);
forward OnCharacterStateLoaded(playerid, sessionToken, operationToken, characterID);
forward OnCharacterStateLoadTimeout(playerid, sessionToken, operationToken, characterID);
forward OnCharacterStateSaveWritten(playerid, sessionToken, operationToken, characterID);
forward OnCharacterStateSaveVerified(playerid, sessionToken, operationToken, characterID);
forward OnCharacterStateSaveTimeout(playerid, sessionToken, operationToken, characterID);
forward OnAccountRegistered(playerid, sessionToken);
forward OnPasswordHashed(playerid, hashid, targetid, sessionToken);
forward OnPasswordVerified(playerid, bool:success, targetid, sessionToken);
forward OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle);
forward OnBcryptTimeout(playerid, sessionToken, operation, operationToken);

stock bool:IsCurrentSession(playerid, sessionToken)
{
    return IsPlayerConnected(playerid) && g_SessionToken[playerid] == sessionToken;
}

stock ClearDatabaseQuery(playerid)
{
    g_DatabaseQuery[playerid][0] = EOS;
    return 1;
}

stock bool:StoreDatabaseQuery(playerid, query[], querySize)
{
    new taggedQuery[MAX_AUTH_QUERY_LENGTH];
    format(taggedQuery, sizeof taggedQuery, "%s /* irp-auth:%d:%d */",
        query, playerid, g_SessionToken[playerid]);
    if (strlen(taggedQuery) >= querySize) return false;

    format(query, querySize, "%s", taggedQuery);
    format(g_DatabaseQuery[playerid], MAX_AUTH_QUERY_LENGTH, "%s", query);
    return g_DatabaseQuery[playerid][0] != EOS;
}

stock FailDatabaseSession(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;

    if (g_CharacterStateLoadTimer[playerid] > 0)
    {
        KillTimer(g_CharacterStateLoadTimer[playerid]);
        g_CharacterStateLoadTimer[playerid] = 0;
    }
    if (g_CharacterStateSaveTimer[playerid] > 0)
    {
        KillTimer(g_CharacterStateSaveTimer[playerid]);
        g_CharacterStateSaveTimer[playerid] = 0;
    }
    g_CharacterPending[playerid] = false;
    g_CharacterStateSaveConfirmed[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);
    g_DatabaseFailed[playerid] = true;
    g_RegistrationAwaitingConfirmation[playerid] = false;
    g_AuthPending[playerid] = false;
    SendClientMessage(playerid, 0xE74C3CFF,
        "Layanan akun mengalami gangguan database. Silakan coba lagi nanti.");
    Kick(playerid);
    return 1;
}

stock CancelBcryptTimeout(playerid)
{
    if (g_BcryptTimeoutTimer[playerid] > 0)
    {
        KillTimer(g_BcryptTimeoutTimer[playerid]);
        g_BcryptTimeoutTimer[playerid] = 0;
    }
    g_BcryptOperationToken[playerid]++;
    return 1;
}

stock FailBcryptSession(playerid)
{
    if (!IsPlayerConnected(playerid)) return 0;
    CancelBcryptTimeout(playerid);
    g_AuthPending[playerid] = false;
    g_BcryptOperation[playerid] = 0;
    SendClientMessage(playerid, 0xE74C3CFF, "Layanan keamanan akun mengalami gangguan.");
    Kick(playerid);
    return 1;
}

stock StartBcryptOperation(playerid, operation)
{
    CancelBcryptTimeout(playerid);
    g_BcryptOperation[playerid] = operation;
    g_BcryptTimeoutTimer[playerid] = SetTimerEx("OnBcryptTimeout",
        BCRYPT_OPERATION_TIMEOUT_MS, false, "iiii", playerid,
        g_SessionToken[playerid], operation, g_BcryptOperationToken[playerid]);
    if (g_BcryptTimeoutTimer[playerid] == 0)
    {
        FailBcryptSession(playerid);
        return 0;
    }
    return 1;
}

stock FinishBcryptOperation(playerid, operation)
{
    if (g_BcryptOperation[playerid] != operation) return 0;
    CancelBcryptTimeout(playerid);
    g_BcryptOperation[playerid] = 0;
    g_AuthPending[playerid] = false;
    return 1;
}

stock ShowRegisterDialog(playerid)
{
    ShowPlayerDialog(playerid, DIALOG_REGISTER, DIALOG_STYLE_PASSWORD,
        "IndonesiaRoleplay - Registrasi",
        "Buat password 8-64 karakter:", "Daftar", "Keluar");
}

stock ShowLoginDialog(playerid, const message[])
{
    ShowPlayerDialog(playerid, DIALOG_LOGIN, DIALOG_STYLE_PASSWORD,
        "IndonesiaRoleplay - Login", message, "Login", "Keluar");
}

main() {}

public OnGameModeInit()
{
    SetGameModeText("IndonesiaRoleplay | Development");
    ShowPlayerMarkers(PLAYER_MARKERS_MODE_GLOBAL);
    ShowNameTags(true);
    UsePlayerPedAnims();

    bcrypt_set_thread_limit(2);
    g_SQL = mysql_connect_file(MYSQL_CONFIG_FILE);
    if (g_SQL == MYSQL_INVALID_HANDLE || mysql_errno(g_SQL) != 0)
    {
        print("[IndonesiaRoleplay] FATAL: MySQL unavailable; authentication is disabled.");
        return 1;
    }
    print("[IndonesiaRoleplay] MySQL connection established.");
    return 1;
}

public OnGameModeExit()
{
    if (g_SQL != MYSQL_INVALID_HANDLE)
    {
        mysql_close(g_SQL);
        g_SQL = MYSQL_INVALID_HANDLE;
    }
    return 1;
}

public OnBcryptTimeout(playerid, sessionToken, operation, operationToken)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (g_BcryptOperationToken[playerid] != operationToken ||
        !g_AuthPending[playerid] || g_BcryptOperation[playerid] != operation) return 1;
    g_BcryptTimeoutTimer[playerid] = 0;
    g_BcryptOperationToken[playerid]++;
    g_AuthPending[playerid] = false;
    g_BcryptOperation[playerid] = 0;
    SendClientMessage(playerid, 0xE74C3CFF, "Proses keamanan akun melewati batas waktu.");
    Kick(playerid);
    return 1;
}

public OnPlayerConnect(playerid)
{
    if (g_CharacterStateLoadTimer[playerid] > 0) KillTimer(g_CharacterStateLoadTimer[playerid]);
    g_CharacterStateLoadTimer[playerid] = 0;
    if (g_CharacterStateSaveTimer[playerid] > 0) KillTimer(g_CharacterStateSaveTimer[playerid]);
    g_CharacterStateSaveTimer[playerid] = 0;
    g_CharacterStateSaveConfirmed[playerid] = false;
    if (g_BcryptTimeoutTimer[playerid] > 0) KillTimer(g_BcryptTimeoutTimer[playerid]);
    g_BcryptTimeoutTimer[playerid] = 0;
    g_BcryptOperationToken[playerid]++;
    g_SessionToken[playerid]++;
    g_LoggedIn[playerid] = false;
    g_AccountID[playerid] = 0;
    g_CharacterID[playerid] = 0;
    g_CharacterSelected[playerid] = false;
    g_CharacterSpawnReady[playerid] = false;
    g_CharacterStateLoaded[playerid] = false;
    g_CharacterPosX[playerid] = 0.0;
    g_CharacterPosY[playerid] = 0.0;
    g_CharacterPosZ[playerid] = 0.0;
    g_CharacterAngle[playerid] = 0.0;
    g_CharacterInterior[playerid] = 0;
    g_CharacterVirtualWorld[playerid] = 0;
    g_CharacterSkin[playerid] = 0;
    g_CharacterHealth[playerid] = 0.0;
    g_CharacterArmor[playerid] = 0.0;
    g_ActiveCharacterName[playerid][0] = EOS;
    g_CharacterPending[playerid] = false;
    g_CharacterDialogOpen[playerid] = false;
    g_CharacterCreateDialogOpen[playerid] = false;
    g_CharacterOperationToken[playerid]++;
    g_CharacterListCount[playerid] = 0;
    g_CharacterListRowCount[playerid] = 0;
    g_CharacterPage[playerid] = 0;
    g_CharacterHasNextPage[playerid] = false;
    g_AuthPending[playerid] = false;
    g_DatabasePending[playerid] = true;
    g_DatabaseFailed[playerid] = false;
    g_RegistrationAwaitingConfirmation[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_ACCOUNT_CHECK;
    ClearDatabaseQuery(playerid);
    g_BcryptOperation[playerid] = 0;
    g_LoginAttempts[playerid] = 0;
    g_AccountName[playerid][0] = EOS;
    g_StoredHash[playerid][0] = EOS;
    TogglePlayerSpectating(playerid, true);

    if (g_SQL == MYSQL_INVALID_HANDLE)
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Layanan akun sedang tidak tersedia. Coba lagi nanti.");
        Kick(playerid);
        return 1;
    }

    new query[MAX_AUTH_QUERY_LENGTH];
    GetPlayerName(playerid, g_AccountName[playerid], MAX_PLAYER_NAME);
    mysql_format(g_SQL, query, sizeof query,
        "SELECT id, password_hash FROM accounts WHERE username = '%e' LIMIT 1",
        g_AccountName[playerid]);
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        FailDatabaseSession(playerid);
        return 1;
    }
    if (!mysql_tquery(g_SQL, query, "OnAccountCheck", "ii",
        playerid, g_SessionToken[playerid]))
    {
        FailDatabaseSession(playerid);
        return 1;
    }
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    if (g_CharacterStateLoadTimer[playerid] > 0) KillTimer(g_CharacterStateLoadTimer[playerid]);
    g_CharacterStateLoadTimer[playerid] = 0;
    if (g_CharacterStateSaveTimer[playerid] > 0) KillTimer(g_CharacterStateSaveTimer[playerid]);
    g_CharacterStateSaveTimer[playerid] = 0;
    g_CharacterStateSaveConfirmed[playerid] = false;
    if (g_BcryptTimeoutTimer[playerid] > 0) KillTimer(g_BcryptTimeoutTimer[playerid]);
    g_BcryptTimeoutTimer[playerid] = 0;
    g_BcryptOperationToken[playerid]++;
    g_SessionToken[playerid]++;
    g_LoggedIn[playerid] = false;
    g_AccountID[playerid] = 0;
    g_CharacterID[playerid] = 0;
    g_CharacterSelected[playerid] = false;
    g_CharacterSpawnReady[playerid] = false;
    g_CharacterStateLoaded[playerid] = false;
    g_CharacterPosX[playerid] = 0.0;
    g_CharacterPosY[playerid] = 0.0;
    g_CharacterPosZ[playerid] = 0.0;
    g_CharacterAngle[playerid] = 0.0;
    g_CharacterInterior[playerid] = 0;
    g_CharacterVirtualWorld[playerid] = 0;
    g_CharacterSkin[playerid] = 0;
    g_CharacterHealth[playerid] = 0.0;
    g_CharacterArmor[playerid] = 0.0;
    g_ActiveCharacterName[playerid][0] = EOS;
    g_CharacterPending[playerid] = false;
    g_CharacterDialogOpen[playerid] = false;
    g_CharacterCreateDialogOpen[playerid] = false;
    g_CharacterOperationToken[playerid]++;
    g_CharacterListCount[playerid] = 0;
    g_CharacterListRowCount[playerid] = 0;
    g_CharacterPage[playerid] = 0;
    g_CharacterHasNextPage[playerid] = false;
    g_AuthPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseFailed[playerid] = false;
    g_RegistrationAwaitingConfirmation[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);
    g_BcryptOperation[playerid] = 0;
    g_StoredHash[playerid][0] = EOS;
    return 1;
}

public OnAccountCheck(playerid, sessionToken)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (g_DatabaseFailed[playerid]) return 1;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);

    if (cache_num_rows() > 0)
    {
        cache_get_value_name_int(0, "id", g_AccountID[playerid]);
        cache_get_value_name(0, "password_hash", g_StoredHash[playerid], ACCOUNT_HASH_LENGTH);
        if (g_AccountID[playerid] <= 0 || g_StoredHash[playerid][0] == EOS)
        {
            SendClientMessage(playerid, 0xE74C3CFF, "Data akun tidak valid. Hubungi administrator.");
            Kick(playerid);
            return 1;
        }
        if (g_RegistrationAwaitingConfirmation[playerid])
        {
            g_RegistrationAwaitingConfirmation[playerid] = false;
            SendClientMessage(playerid, 0x2ECC71FF,
                "Registrasi berhasil. Silakan login.");
        }
        g_AuthPending[playerid] = false;
        ShowLoginDialog(playerid, "Akun ditemukan. Masukkan password Anda:");
    }
    else
    {
        if (g_RegistrationAwaitingConfirmation[playerid])
        {
            FailDatabaseSession(playerid);
            return 1;
        }
        g_AuthPending[playerid] = false;
        ShowRegisterDialog(playerid);
    }
    return 1;
}


/*
 * BlueG MySQL R41-4 calls OnQueryError when an asynchronous query fails.
 * Authentication must fail closed: never interpret a failed SELECT as a
 * missing account and offer registration.
 */
public OnQueryError(errorid, const error[], const callback[], const query[], MySQL:handle)
{
    #pragma unused error, handle

    // Ignore failures from unrelated database features; only auth callbacks
    // may invalidate pending authentication sessions.
    if (strcmp(callback, "OnAccountCheck", true) != 0 &&
        strcmp(callback, "OnAccountRegistered", true) != 0 &&
        strcmp(callback, "OnCharacterList", true) != 0 &&
        strcmp(callback, "OnCharacterVerify", true) != 0 &&
        strcmp(callback, "OnCharacterCreated", true) != 0 &&
        strcmp(callback, "OnCharacterReadback", true) != 0 &&
        strcmp(callback, "OnCharacterStateLoaded", true) != 0 &&
        strcmp(callback, "OnCharacterStateSaveWritten", true) != 0 &&
        strcmp(callback, "OnCharacterStateSaveVerified", true) != 0)
    {
        return 1;
    }

    new failedOperation = DB_OPERATION_ACCOUNT_REGISTER;
    if (strcmp(callback, "OnAccountCheck", true) == 0) failedOperation = DB_OPERATION_ACCOUNT_CHECK;
    else if (strcmp(callback, "OnCharacterList", true) == 0) failedOperation = DB_OPERATION_CHARACTER_LIST;
    else if (strcmp(callback, "OnCharacterVerify", true) == 0) failedOperation = DB_OPERATION_CHARACTER_VERIFY;
    else if (strcmp(callback, "OnCharacterCreated", true) == 0) failedOperation = DB_OPERATION_CHARACTER_CREATE;
    else if (strcmp(callback, "OnCharacterReadback", true) == 0) failedOperation = DB_OPERATION_CHARACTER_READBACK;
    else if (strcmp(callback, "OnCharacterStateLoaded", true) == 0) failedOperation = DB_OPERATION_CHARACTER_STATE_LOAD;
    else if (strcmp(callback, "OnCharacterStateSaveWritten", true) == 0 || strcmp(callback, "OnCharacterStateSaveVerified", true) == 0) failedOperation = DB_OPERATION_CHARACTER_STATE_SAVE;

    printf("[IndonesiaRoleplay] Authentication query failed (error %d).", errorid);

    for (new playerid = 0; playerid < MAX_PLAYERS; playerid++)
    {
        if (IsPlayerConnected(playerid) && g_DatabasePending[playerid] &&
            g_DatabaseOperation[playerid] == failedOperation &&
            g_DatabaseQuery[playerid][0] != EOS &&
            strcmp(g_DatabaseQuery[playerid], query, false) == 0)
        {
            if (g_CharacterStateLoadTimer[playerid] > 0)
            {
                KillTimer(g_CharacterStateLoadTimer[playerid]);
                g_CharacterStateLoadTimer[playerid] = 0;
            }
            if (g_CharacterStateSaveTimer[playerid] > 0)
            {
                KillTimer(g_CharacterStateSaveTimer[playerid]);
                g_CharacterStateSaveTimer[playerid] = 0;
            }
            g_DatabasePending[playerid] = false;
            g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
            ClearDatabaseQuery(playerid);
            if (failedOperation == DB_OPERATION_CHARACTER_CREATE && (errorid == 1062 || errorid == 1644))
            {
                g_CharacterPending[playerid] = false;
                g_CharacterCreateDialogOpen[playerid] = false;
                if (errorid == 1062)
                    SendClientMessage(playerid, 0xE7B84BFF, "Nama karakter sudah digunakan. Pilih nama lain.");
                else
                    SendClientMessage(playerid, 0xE7B84BFF, "Batas dua karakter per akun sudah tercapai.");
                StartCharacterList(playerid);
                continue;
            }
            g_CharacterPending[playerid] = false;
            g_CharacterCreateDialogOpen[playerid] = false;
            g_DatabaseFailed[playerid] = true;
            g_RegistrationAwaitingConfirmation[playerid] = false;
            g_AuthPending[playerid] = false;
            SendClientMessage(playerid, 0xE74C3CFF,
                "Layanan akun mengalami gangguan database. Silakan coba lagi nanti.");
            Kick(playerid);
        }
    }
    return 1;
}


stock StartCharacterList(playerid)
{
    if (!IsPlayerConnected(playerid) || !g_LoggedIn[playerid] ||
        g_AccountID[playerid] <= 0 || g_CharacterPending[playerid]) return 0;

    new query[MAX_AUTH_QUERY_LENGTH];
    new operationToken = ++g_CharacterOperationToken[playerid];
    mysql_format(g_SQL, query, sizeof query,
        "SELECT id, character_name FROM characters WHERE account_id = %d ORDER BY id ASC LIMIT 21 OFFSET %d",
        g_AccountID[playerid], g_CharacterPage[playerid] * 20);

    g_CharacterPending[playerid] = true;
    g_DatabasePending[playerid] = true;
    g_CharacterListCount[playerid] = 0;
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_LIST;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterList", "iii",
        playerid, g_SessionToken[playerid], operationToken))
    {
        g_CharacterPending[playerid] = false;
        g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
        ClearDatabaseQuery(playerid);
        FailDatabaseSession(playerid);
        return 0;
    }
    return 1;
}

public OnCharacterList(playerid, sessionToken, operationToken)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_LIST) return 1;

    g_CharacterPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);

    new rows = cache_num_rows();
    new dialogText[1024], line[96];
    g_CharacterListCount[playerid] = 0;
    g_CharacterListRowCount[playerid] = 0;
    g_CharacterHasNextPage[playerid] = (rows > 20);
    if (g_CharacterPage[playerid] > 0)
    {
        format(line, sizeof line, "<< Halaman sebelumnya\n");
        strcat(dialogText, line, sizeof dialogText);
        g_CharacterListIDs[playerid][g_CharacterListRowCount[playerid]++] = -1;
    }
    for (new row = 0; row < rows && row < 20; row++)
    {
        new characterID, characterName[25];
        cache_get_value_name_int(row, "id", characterID);
        cache_get_value_name(row, "character_name", characterName, sizeof characterName);
        if (characterID <= 0 || characterName[0] == EOS) continue;

        format(line, sizeof line, "%s\n", characterName);
        // Check dialog capacity before adding either text or its row-to-ID mapping.
        if (strlen(dialogText) + strlen(line) >= sizeof dialogText - 1) break;

        // Keep display rows mapped to database IDs; never treat listitem as an ID.
        new slot = g_CharacterListCount[playerid];
        strcat(dialogText, line, sizeof dialogText);
        format(g_CharacterListNames[playerid][slot], 25, "%s", characterName);
        g_CharacterListIDs[playerid][g_CharacterListRowCount[playerid]++] = characterID;
        g_CharacterListCount[playerid]++;
    }

    if (g_CharacterListCount[playerid] == 0 && g_CharacterPage[playerid] > 0)
    {
        g_CharacterPage[playerid]--;
        SendClientMessage(playerid, 0xE7B84BFF,
            "Halaman berubah karena data karakter diperbarui. Daftar dimuat ulang.");
        StartCharacterList(playerid);
        return 1;
    }

    if (g_CharacterHasNextPage[playerid])
    {
        format(line, sizeof line, ">> Halaman berikutnya\n");
        strcat(dialogText, line, sizeof dialogText);
        g_CharacterListIDs[playerid][g_CharacterListRowCount[playerid]++] = -2;
    }

    format(line, sizeof line, "+ Buat karakter baru\n");
    if (strlen(dialogText) + strlen(line) < sizeof dialogText - 1 &&
        g_CharacterListRowCount[playerid] < 23)
    {
        strcat(dialogText, line, sizeof dialogText);
        g_CharacterListIDs[playerid][g_CharacterListRowCount[playerid]++] = -3;
    }

    if (!ShowPlayerDialog(playerid, DIALOG_CHARACTER_LIST, DIALOG_STYLE_LIST,
        "IndonesiaRoleplay - Pilih Karakter", dialogText, "Pilih", "Keluar")) return 1;
    g_CharacterDialogOpen[playerid] = true;
    return 1;
}


stock ShowCharacterCreateDialog(playerid)
{
    g_CharacterCreateDialogOpen[playerid] = true;
    if (!ShowPlayerDialog(playerid, DIALOG_CHARACTER_CREATE, DIALOG_STYLE_INPUT,
        "IndonesiaRoleplay - Buat Karakter",
        "Masukkan nama karakter (3-24 karakter). Gunakan huruf, angka, dan underscore.",
        "Buat", "Kembali"))
    {
        g_CharacterCreateDialogOpen[playerid] = false;
        SendClientMessage(playerid, 0xE74C3CFF, "Dialog pembuatan karakter tidak dapat ditampilkan.");
        StartCharacterList(playerid);
    }
    return 1;
}

stock bool:IsValidCharacterName(const name[])
{
    new length = strlen(name);
    if (length < 3 || length > 24) return false;

    new bool:previousUnderscore = false;
    for (new i = 0; i < length; i++)
    {
        new character = name[i];
        if ((character >= 'A' && character <= 'Z') ||
            (character >= 'a' && character <= 'z') ||
            (character >= '0' && character <= '9'))
        {
            previousUnderscore = false;
            continue;
        }
        if (character == '_' && i > 0 && i < length - 1 && !previousUnderscore)
        {
            previousUnderscore = true;
            continue;
        }
        return false;
    }
    return true;
}

stock StartCharacterCreate(playerid, const characterName[])
{
    if (!IsPlayerConnected(playerid) || !g_LoggedIn[playerid] ||
        g_AccountID[playerid] <= 0 || g_CharacterPending[playerid] ||
        g_CharacterSelected[playerid] || !IsValidCharacterName(characterName)) return 0;

    new query[MAX_AUTH_QUERY_LENGTH];
    new operationToken = ++g_CharacterOperationToken[playerid];
    mysql_format(g_SQL, query, sizeof query,
        "INSERT INTO characters (account_id, character_name) VALUES (%d, '%e')",
        g_AccountID[playerid], characterName);

    g_CharacterPending[playerid] = true;
    g_DatabasePending[playerid] = true;
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_CREATE;
    g_CharacterCreateDialogOpen[playerid] = false;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        FailDatabaseSession(playerid);
        return 0;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterCreated", "iii",
        playerid, g_SessionToken[playerid], operationToken))
    {
        FailDatabaseSession(playerid);
        return 0;
    }
    return 1;
}

public OnCharacterCreated(playerid, sessionToken, operationToken)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_CREATE) return 1;

    new characterID = cache_insert_id();
    if (characterID <= 0)
    {
        FailDatabaseSession(playerid);
        return 1;
    }

    new query[MAX_AUTH_QUERY_LENGTH];
    mysql_format(g_SQL, query, sizeof query,
        "SELECT id, character_name FROM characters WHERE id = %d AND account_id = %d LIMIT 1",
        characterID, g_AccountID[playerid]);
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_READBACK;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        FailDatabaseSession(playerid);
        return 1;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterReadback", "iiii",
        playerid, sessionToken, operationToken, characterID))
    {
        FailDatabaseSession(playerid);
        return 1;
    }
    return 1;
}

public OnCharacterReadback(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_READBACK) return 1;

    g_CharacterPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);

    if (cache_num_rows() != 1)
    {
        SendClientMessage(playerid, 0xE74C3CFF,
            "Karakter tersimpan tetapi verifikasi kepemilikan gagal. Hubungi administrator.");
        Kick(playerid);
        return 1;
    }

    new verifiedID, characterName[25];
    cache_get_value_name_int(0, "id", verifiedID);
    cache_get_value_name(0, "character_name", characterName, sizeof characterName);
    if (verifiedID != characterID || characterName[0] == EOS)
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Verifikasi karakter gagal. Hubungi administrator.");
        Kick(playerid);
        return 1;
    }

    g_CharacterID[playerid] = verifiedID;
    g_CharacterSelected[playerid] = true;
    g_CharacterSpawnReady[playerid] = false;
    g_CharacterStateLoaded[playerid] = false;
    format(g_ActiveCharacterName[playerid], 25, "%s", characterName);
    TogglePlayerSpectating(playerid, true);
    SendClientMessage(playerid, 0x2ECC71FF,
        "Karakter berhasil dibuat dan diverifikasi. Memeriksa state tersimpan; spawn tetap terkunci.");
    StartCharacterStateLoad(playerid, verifiedID);
    return 1;
}

stock bool:IsCharacterStateColumnNull(row, const columnName[])
{
    new bool:isNull;
    // Treat a cache accessor failure as missing data; never load implicit zeroes.
    if (!cache_is_value_name_null(row, columnName, isNull)) return true;
    return isNull;
}

stock StartCharacterStateLoad(playerid, characterID)
{
    if (!IsPlayerConnected(playerid) || !g_LoggedIn[playerid] ||
        !g_CharacterSelected[playerid] || g_CharacterID[playerid] != characterID ||
        g_AccountID[playerid] <= 0 || characterID <= 0 || g_CharacterPending[playerid]) return 0;

    new query[MAX_AUTH_QUERY_LENGTH];
    new operationToken = ++g_CharacterOperationToken[playerid];
    mysql_format(g_SQL, query, sizeof query,
        "/* irp_state_load p=%d s=%d o=%d */ SELECT p.pos_x, p.pos_y, p.pos_z, p.angle, p.interior_id, p.virtual_world, s.skin_id, s.health, s.armor FROM characters c INNER JOIN character_positions p ON p.character_id = c.id INNER JOIN character_stats s ON s.character_id = c.id WHERE c.id = %d AND c.account_id = %d LIMIT 1",
        playerid, g_SessionToken[playerid], operationToken, characterID, g_AccountID[playerid]);

    g_CharacterPending[playerid] = true;
    g_DatabasePending[playerid] = true;
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_STATE_LOAD;
    g_CharacterStateLoaded[playerid] = false;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    g_CharacterStateLoadTimer[playerid] = SetTimerEx("OnCharacterStateLoadTimeout", CHARACTER_STATE_LOAD_TIMEOUT_MS, false, "iiii",
        playerid, g_SessionToken[playerid], operationToken, characterID);
    if (!g_CharacterStateLoadTimer[playerid])
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterStateLoaded", "iiii",
        playerid, g_SessionToken[playerid], operationToken, characterID))
    {
        g_CharacterPending[playerid] = false;
        g_DatabasePending[playerid] = false;
        g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
        ClearDatabaseQuery(playerid);
        FailDatabaseSession(playerid);
        return 0;
    }
    return 1;
}

public OnCharacterStateLoadTimeout(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] ||
        g_CharacterID[playerid] != characterID || !g_CharacterPending[playerid] ||
        !g_DatabasePending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_STATE_LOAD) return 1;

    // The one-shot timer has fired. Invalidate the exact pending load before
    // failing closed so a late callback cannot affect this or a reused slot.
    g_CharacterStateLoadTimer[playerid] = 0;
    g_CharacterPending[playerid] = false;
    g_CharacterOperationToken[playerid]++;
    FailDatabaseSession(playerid);
    return 1;
}

public OnCharacterStateLoaded(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] ||
        g_CharacterID[playerid] != characterID || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_STATE_LOAD) return 1;

    if (g_CharacterStateLoadTimer[playerid] > 0)
    {
        KillTimer(g_CharacterStateLoadTimer[playerid]);
        g_CharacterStateLoadTimer[playerid] = 0;
    }
    g_CharacterPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);
    g_CharacterStateLoaded[playerid] = false;
    g_CharacterSpawnReady[playerid] = false;

    if (cache_num_rows() != 1)
    {
        SendClientMessage(playerid, 0xE74C3CFF,
            "State karakter tidak ditemukan atau tidak konsisten. Spawn tetap terkunci; hubungi administrator.");
        return 1;
    }

    if (IsCharacterStateColumnNull(0, "pos_x") ||
        IsCharacterStateColumnNull(0, "pos_y") ||
        IsCharacterStateColumnNull(0, "pos_z") ||
        IsCharacterStateColumnNull(0, "angle") ||
        IsCharacterStateColumnNull(0, "interior_id") ||
        IsCharacterStateColumnNull(0, "virtual_world") ||
        IsCharacterStateColumnNull(0, "skin_id") ||
        IsCharacterStateColumnNull(0, "health") ||
        IsCharacterStateColumnNull(0, "armor"))
    {
        SendClientMessage(playerid, 0xE7B84BFF,
            "State karakter belum lengkap. Tidak ada nilai awal otomatis; spawn tetap terkunci.");
        return 1;
    }

    new interiorID, virtualWorld, skinID;
    new Float:posX, Float:posY, Float:posZ, Float:angle, Float:health, Float:armor;
    new bool:stateReadOK = true;
    if (!cache_get_value_name_float(0, "pos_x", posX)) stateReadOK = false;
    if (!cache_get_value_name_float(0, "pos_y", posY)) stateReadOK = false;
    if (!cache_get_value_name_float(0, "pos_z", posZ)) stateReadOK = false;
    if (!cache_get_value_name_float(0, "angle", angle)) stateReadOK = false;
    if (!cache_get_value_name_int(0, "interior_id", interiorID)) stateReadOK = false;
    if (!cache_get_value_name_int(0, "virtual_world", virtualWorld)) stateReadOK = false;
    if (!cache_get_value_name_int(0, "skin_id", skinID)) stateReadOK = false;
    if (!cache_get_value_name_float(0, "health", health)) stateReadOK = false;
    if (!cache_get_value_name_float(0, "armor", armor)) stateReadOK = false;

    if (!stateReadOK)
    {
        SendClientMessage(playerid, 0xE74C3CFF,
            "Pembacaan state karakter gagal. Tidak ada nilai default yang digunakan; spawn tetap terkunci.");
        return 1;
    }

    if (posX < -3000.0 || posX > 3000.0 ||
        posY < -3000.0 || posY > 3000.0 ||
        posZ < -1000.0 || posZ > 3000.0 ||
        angle < 0.0 || angle >= 360.0 ||
        interiorID < 0 || interiorID > 255 ||
        virtualWorld < 0 ||
        skinID < 0 || skinID > 311 || skinID == 74 ||
        health <= 0.0 || health > 255.0 ||
        armor < 0.0 || armor > 255.0)
    {
        SendClientMessage(playerid, 0xE74C3CFF,
            "State karakter berisi nilai di luar batas validasi. Spawn tetap terkunci; hubungi administrator.");
        return 1;
    }

    g_CharacterPosX[playerid] = posX;
    g_CharacterPosY[playerid] = posY;
    g_CharacterPosZ[playerid] = posZ;
    g_CharacterAngle[playerid] = angle;
    g_CharacterInterior[playerid] = interiorID;
    g_CharacterVirtualWorld[playerid] = virtualWorld;
    g_CharacterSkin[playerid] = skinID;
    g_CharacterHealth[playerid] = health;
    g_CharacterArmor[playerid] = armor;
    g_CharacterStateLoaded[playerid] = true;

    SendClientMessage(playerid, 0x2ECC71FF,
        "State karakter berhasil dimuat dan divalidasi. Spawn tetap terkunci sampai kebijakan spawn disetujui dan diuji.");
    return 1;
}

// Persist one complete snapshot sampled from server state. This API is gated
// on the approved gameplay state; it never accepts client-supplied values.
stock StartCharacterStateSave(playerid)
{
    if (!IsPlayerConnected(playerid) || !g_LoggedIn[playerid] ||
        !g_CharacterSelected[playerid] || !g_CharacterStateLoaded[playerid] ||
        !g_CharacterSpawnReady[playerid] || g_CharacterID[playerid] <= 0 ||
        g_AccountID[playerid] <= 0 || g_CharacterPending[playerid] ||
        g_DatabasePending[playerid]) return 0;

    new Float:posX, Float:posY, Float:posZ, Float:angle;
    new Float:health, Float:armor;
    if (!GetPlayerPos(playerid, posX, posY, posZ) ||
        !GetPlayerFacingAngle(playerid, angle) ||
        !GetPlayerHealth(playerid, health) ||
        !GetPlayerArmour(playerid, armor)) return 0;

    new interiorID = GetPlayerInterior(playerid);
    new virtualWorld = GetPlayerVirtualWorld(playerid);
    new skinID = GetPlayerSkin(playerid);
    if (posX < -3000.0 || posX > 3000.0 ||
        posY < -3000.0 || posY > 3000.0 ||
        posZ < -1000.0 || posZ > 3000.0 ||
        angle < 0.0 || angle >= 360.0 ||
        interiorID < 0 || interiorID > 255 || virtualWorld < 0 ||
        skinID < 0 || skinID > 311 || skinID == 74 ||
        health <= 0.0 || health > 255.0 ||
        armor < 0.0 || armor > 255.0) return 0;

    // Match migration 003 DECIMAL scales before writing and exact readback.
    posX = floatround(posX * 10000.0) / 10000.0;
    posY = floatround(posY * 10000.0) / 10000.0;
    posZ = floatround(posZ * 10000.0) / 10000.0;
    angle = floatround(angle * 1000.0) / 1000.0;
    health = floatround(health * 100.0) / 100.0;
    armor = floatround(armor * 100.0) / 100.0;

    g_CharacterPosX[playerid] = posX;
    g_CharacterPosY[playerid] = posY;
    g_CharacterPosZ[playerid] = posZ;
    g_CharacterAngle[playerid] = angle;
    g_CharacterInterior[playerid] = interiorID;
    g_CharacterVirtualWorld[playerid] = virtualWorld;
    g_CharacterSkin[playerid] = skinID;
    g_CharacterHealth[playerid] = health;
    g_CharacterArmor[playerid] = armor;

    new query[MAX_AUTH_QUERY_LENGTH];
    new operationToken = ++g_CharacterOperationToken[playerid];
    mysql_format(g_SQL, query, sizeof query,
        "/* irp_state_save p=%d s=%d o=%d */ UPDATE characters c INNER JOIN character_positions p ON p.character_id=c.id INNER JOIN character_stats s ON s.character_id=c.id SET p.pos_x=%f,p.pos_y=%f,p.pos_z=%f,p.angle=%f,p.interior_id=%d,p.virtual_world=%d,p.updated_at=NOW(),s.skin_id=%d,s.health=%f,s.armor=%f,s.updated_at=NOW() WHERE c.id=%d AND c.account_id=%d",
        playerid, g_SessionToken[playerid], operationToken,
        posX, posY, posZ, angle, interiorID, virtualWorld, skinID,
        health, armor, g_CharacterID[playerid], g_AccountID[playerid]);

    g_CharacterPending[playerid] = true;
    g_DatabasePending[playerid] = true;
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_STATE_SAVE;
    g_CharacterStateSaveConfirmed[playerid] = false;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    g_CharacterStateSaveTimer[playerid] = SetTimerEx("OnCharacterStateSaveTimeout",
        CHARACTER_STATE_SAVE_TIMEOUT_MS, false, "iiii",
        playerid, g_SessionToken[playerid], operationToken, g_CharacterID[playerid]);
    if (!g_CharacterStateSaveTimer[playerid])
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterStateSaveWritten", "iiii",
        playerid, g_SessionToken[playerid], operationToken, g_CharacterID[playerid]))
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    return 1;
}

public OnCharacterStateSaveTimeout(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] ||
        g_CharacterID[playerid] != characterID || !g_CharacterPending[playerid] ||
        !g_DatabasePending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_STATE_SAVE) return 1;

    g_CharacterStateSaveTimer[playerid] = 0;
    g_CharacterPending[playerid] = false;
    g_CharacterOperationToken[playerid]++;
    g_CharacterStateSaveConfirmed[playerid] = false;
    FailDatabaseSession(playerid);
    return 1;
}

public OnCharacterStateSaveWritten(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] ||
        g_CharacterID[playerid] != characterID || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_STATE_SAVE) return 1;

    // Verify the exact complete snapshot after the autocommit UPDATE completes.
    new query[MAX_AUTH_QUERY_LENGTH];
    mysql_format(g_SQL, query, sizeof query,
        "/* irp_state_save_verify p=%d s=%d o=%d */ SELECT c.id FROM characters c INNER JOIN character_positions p ON p.character_id=c.id INNER JOIN character_stats s ON s.character_id=c.id WHERE c.id=%d AND c.account_id=%d AND p.pos_x=%f AND p.pos_y=%f AND p.pos_z=%f AND p.angle=%f AND p.interior_id=%d AND p.virtual_world=%d AND s.skin_id=%d AND s.health=%f AND s.armor=%f LIMIT 1",
        playerid, sessionToken, operationToken, characterID, g_AccountID[playerid],
        g_CharacterPosX[playerid], g_CharacterPosY[playerid], g_CharacterPosZ[playerid],
        g_CharacterAngle[playerid], g_CharacterInterior[playerid],
        g_CharacterVirtualWorld[playerid], g_CharacterSkin[playerid],
        g_CharacterHealth[playerid], g_CharacterArmor[playerid]);
    if (!StoreDatabaseQuery(playerid, query, sizeof query) ||
        !mysql_tquery(g_SQL, query, "OnCharacterStateSaveVerified", "iiii",
            playerid, sessionToken, operationToken, characterID))
    {
        FailDatabaseSession(playerid);
        return 1;
    }
    return 1;
}

public OnCharacterStateSaveVerified(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] ||
        g_CharacterID[playerid] != characterID || g_AccountID[playerid] <= 0 ||
        !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_STATE_SAVE) return 1;

    if (cache_num_rows() != 1)
    {
        g_CharacterStateSaveConfirmed[playerid] = false;
        FailDatabaseSession(playerid);
        return 1;
    }
    if (g_CharacterStateSaveTimer[playerid] > 0)
    {
        KillTimer(g_CharacterStateSaveTimer[playerid]);
        g_CharacterStateSaveTimer[playerid] = 0;
    }
    g_CharacterPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);
    g_CharacterStateSaveConfirmed[playerid] = true;
    SendClientMessage(playerid, 0x2ECC71FF,
        "Snapshot karakter tersimpan dan terverifikasi di database.");
    return 1;
}

stock StartCharacterVerify(playerid, characterID)
{
    if (!IsPlayerConnected(playerid) || !g_LoggedIn[playerid] ||
        g_AccountID[playerid] <= 0 || characterID <= 0 ||
        g_CharacterPending[playerid]) return 0;

    new query[MAX_AUTH_QUERY_LENGTH];
    new operationToken = ++g_CharacterOperationToken[playerid];
    mysql_format(g_SQL, query, sizeof query,
        "SELECT id, character_name FROM characters WHERE id = %d AND account_id = %d LIMIT 1",
        characterID, g_AccountID[playerid]);

    g_CharacterPending[playerid] = true;
    g_DatabasePending[playerid] = true;
    g_DatabaseOperation[playerid] = DB_OPERATION_CHARACTER_VERIFY;
    if (!StoreDatabaseQuery(playerid, query, sizeof query))
    {
        g_CharacterPending[playerid] = false;
        FailDatabaseSession(playerid);
        return 0;
    }
    if (!mysql_tquery(g_SQL, query, "OnCharacterVerify", "iiii",
        playerid, g_SessionToken[playerid], operationToken, characterID))
    {
        g_CharacterPending[playerid] = false;
        g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
        ClearDatabaseQuery(playerid);
        FailDatabaseSession(playerid);
        return 0;
    }
    return 1;
}

public OnCharacterVerify(playerid, sessionToken, operationToken, characterID)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (!g_LoggedIn[playerid] || !g_CharacterPending[playerid] ||
        g_CharacterOperationToken[playerid] != operationToken ||
        g_DatabaseOperation[playerid] != DB_OPERATION_CHARACTER_VERIFY) return 1;

    g_CharacterPending[playerid] = false;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);

    if (cache_num_rows() != 1)
    {
        SendClientMessage(playerid, 0xE74C3CFF,
            "Karakter tidak ditemukan atau bukan milik akun ini. Daftar dimuat ulang.");
        StartCharacterList(playerid);
        return 1;
    }

    new verifiedID, characterName[25];
    cache_get_value_name_int(0, "id", verifiedID);
    cache_get_value_name(0, "character_name", characterName, sizeof characterName);
    if (verifiedID != characterID || characterName[0] == EOS)
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Data karakter tidak valid.");
        StartCharacterList(playerid);
        return 1;
    }

    g_CharacterID[playerid] = verifiedID;
    g_CharacterSelected[playerid] = true;
    g_CharacterSpawnReady[playerid] = false;
    g_CharacterStateLoaded[playerid] = false;
    format(g_ActiveCharacterName[playerid], 25, "%s", characterName);
    TogglePlayerSpectating(playerid, true);
    SendClientMessage(playerid, 0x2ECC71FF,
        "Karakter terverifikasi. Memuat state tersimpan; spawn tetap terkunci hingga kebijakan spawn diuji.");
    StartCharacterStateLoad(playerid, verifiedID);
    return 1;
}

public OnPlayerRequestSpawn(playerid)
{
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] || g_CharacterID[playerid] <= 0 || !g_CharacterSpawnReady[playerid])
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Spawn belum tersedia karena lokasi spawn belum dikonfigurasi.");
        return 0;
    }
    return 1;
}

public OnPlayerText(playerid, text[])
{
    #pragma unused text
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] || g_CharacterID[playerid] <= 0 || !g_CharacterSpawnReady[playerid])
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Chat hanya tersedia setelah karakter aktif.");
        return 0;
    }
    return 1;
}

public OnPlayerSpawn(playerid)
{
    if (!g_LoggedIn[playerid] || !g_CharacterSelected[playerid] || g_CharacterID[playerid] <= 0 || !g_CharacterSpawnReady[playerid])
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
    if (!g_CharacterSelected[playerid] || g_CharacterID[playerid] <= 0 || !g_CharacterSpawnReady[playerid])
    {
        SendClientMessage(playerid, 0xE74C3CFF, "Anda harus memilih karakter terlebih dahulu.");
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
    if (dialogid == DIALOG_CHARACTER_CREATE)
    {
        if (!g_CharacterCreateDialogOpen[playerid]) return 1;
        g_CharacterCreateDialogOpen[playerid] = false;
        if (!response)
        {
            StartCharacterList(playerid);
            return 1;
        }
        if (!g_LoggedIn[playerid] || g_CharacterPending[playerid] || g_CharacterSelected[playerid]) return 1;
        if (!IsValidCharacterName(inputtext))
        {
            SendClientMessage(playerid, 0xE7B84BFF,
                "Nama harus 3-24 karakter: hanya huruf, angka, dan underscore; underscore tidak boleh berurutan atau di ujung.");
            ShowCharacterCreateDialog(playerid);
            return 1;
        }
        StartCharacterCreate(playerid, inputtext);
        return 1;
    }
    if (dialogid == DIALOG_CHARACTER_LIST)
    {
        // Consume the displayed list exactly once; ignore duplicate/stale responses.
        if (!g_CharacterDialogOpen[playerid]) return 1;
        g_CharacterDialogOpen[playerid] = false;
        if (!response) { Kick(playerid); return 1; }
        if (!g_LoggedIn[playerid] || g_CharacterPending[playerid] ||
            listitem < 0 || listitem >= g_CharacterListRowCount[playerid]) return 1;
        new selectedEntry = g_CharacterListIDs[playerid][listitem];
        if (selectedEntry == -1)
        {
            if (g_CharacterPage[playerid] > 0) g_CharacterPage[playerid]--;
            StartCharacterList(playerid);
        }
        else if (selectedEntry == -2)
        {
            if (g_CharacterHasNextPage[playerid]) g_CharacterPage[playerid]++;
            StartCharacterList(playerid);
        }
        else if (selectedEntry == -3)
        {
            ShowCharacterCreateDialog(playerid);
        }
        else if (selectedEntry > 0)
        {
            StartCharacterVerify(playerid, selectedEntry);
        }
        return 1;
    }
    if (dialogid != DIALOG_REGISTER && dialogid != DIALOG_LOGIN) return 0;
    if (!response)
    {
        Kick(playerid);
        return 1;
    }
    if (g_AuthPending[playerid]) return 1;

    new passwordLength = strlen(inputtext);
    if (dialogid == DIALOG_REGISTER)
    {
        if (passwordLength < 8 || passwordLength > MAX_ACCOUNT_PASSWORD)
        {
            ShowRegisterDialog(playerid);
            return 1;
        }
        g_AuthPending[playerid] = true;
        if (!StartBcryptOperation(playerid, BCRYPT_OPERATION_HASH)) return 1;
        if (!bcrypt_hash(playerid, "OnPasswordHashed", inputtext, BCRYPT_COST,
            "ii", playerid, g_SessionToken[playerid])) FailBcryptSession(playerid);
        return 1;
    }

    if (passwordLength < 1 || passwordLength > MAX_ACCOUNT_PASSWORD)
    {
        ShowLoginDialog(playerid, "Password tidak valid. Masukkan kembali:");
        return 1;
    }
    g_AuthPending[playerid] = true;
    if (!StartBcryptOperation(playerid, BCRYPT_OPERATION_VERIFY)) return 1;
    if (!bcrypt_verify(playerid, "OnPasswordVerified", inputtext,
        g_StoredHash[playerid], "ii", playerid, g_SessionToken[playerid])) FailBcryptSession(playerid);
    return 1;
}

public OnPasswordHashed(playerid, hashid, targetid, sessionToken)
{
    if (!IsCurrentSession(targetid, sessionToken) || playerid != targetid) return 1;
    if (!FinishBcryptOperation(targetid, BCRYPT_OPERATION_HASH)) return 1;

    new passwordHash[ACCOUNT_HASH_LENGTH], query[MAX_AUTH_QUERY_LENGTH];
    bcrypt_get_hash(passwordHash, sizeof passwordHash);
    if (passwordHash[0] == EOS)
    {
        g_AuthPending[targetid] = false;
        SendClientMessage(targetid, 0xE74C3CFF, "Pembuatan hash gagal. Silakan coba lagi.");
        ShowRegisterDialog(targetid);
        return 1;
    }

    mysql_format(g_SQL, query, sizeof query,
        "INSERT INTO accounts (username, password_hash) VALUES ('%e', '%e')",
        g_AccountName[targetid], passwordHash);
    g_AuthPending[targetid] = true;
    g_DatabasePending[targetid] = true;
    g_DatabaseOperation[targetid] = DB_OPERATION_ACCOUNT_REGISTER;
    if (!StoreDatabaseQuery(targetid, query, sizeof query))
    {
        FailDatabaseSession(targetid);
        return 1;
    }
    if (!mysql_tquery(g_SQL, query, "OnAccountRegistered", "ii",
        targetid, sessionToken))
    {
        FailDatabaseSession(targetid);
        return 1;
    }
    return 1;
}

public OnAccountRegistered(playerid, sessionToken)
{
    if (!IsCurrentSession(playerid, sessionToken)) return 1;
    if (g_DatabaseFailed[playerid]) return 1;
    g_DatabasePending[playerid] = false;
    g_DatabaseOperation[playerid] = DB_OPERATION_NONE;
    ClearDatabaseQuery(playerid);

    if (cache_affected_rows() > 0)
    {
        g_RegistrationAwaitingConfirmation[playerid] = true;
        new query[MAX_AUTH_QUERY_LENGTH];
        mysql_format(g_SQL, query, sizeof query,
            "SELECT id, password_hash FROM accounts WHERE username = '%e' LIMIT 1",
            g_AccountName[playerid]);
        g_DatabasePending[playerid] = true;
        g_DatabaseOperation[playerid] = DB_OPERATION_ACCOUNT_CHECK;
        if (!StoreDatabaseQuery(playerid, query, sizeof query))
        {
            FailDatabaseSession(playerid);
            return 1;
        }
        if (!mysql_tquery(g_SQL, query, "OnAccountCheck", "ii",
            playerid, sessionToken))
        {
            FailDatabaseSession(playerid);
            return 1;
        }
    }
    else
    {
        g_AuthPending[playerid] = false;
        SendClientMessage(playerid, 0xE74C3CFF,
            "Registrasi gagal atau nama sudah digunakan. Silakan coba lagi.");
        ShowRegisterDialog(playerid);
    }
    return 1;
}

public OnPasswordVerified(playerid, bool:success, targetid, sessionToken)
{
    if (!IsCurrentSession(targetid, sessionToken) || playerid != targetid) return 1;
    if (!FinishBcryptOperation(targetid, BCRYPT_OPERATION_VERIFY)) return 1;

    if (success)
    {
        g_LoggedIn[targetid] = true;
        g_LoginAttempts[targetid] = 0;
        g_CharacterID[targetid] = 0;
        g_CharacterSelected[targetid] = false;
        TogglePlayerSpectating(targetid, true);
        SendClientMessage(targetid, 0x2ECC71FF,
            "Login berhasil. Memuat daftar karakter...");
        StartCharacterList(targetid);
    }
    else
    {
        g_LoginAttempts[targetid]++;
        if (g_LoginAttempts[targetid] >= 3)
        {
            SendClientMessage(targetid, 0xE74C3CFF, "Terlalu banyak percobaan login.");
            Kick(targetid);
            return 1;
        }
        ShowLoginDialog(targetid, "Password salah. Silakan coba lagi:");
    }
    return 1;
}
