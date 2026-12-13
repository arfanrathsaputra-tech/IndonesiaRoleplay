/*
 * Disposable client protocol probe.
 * This gamemode is for isolated localhost/CI testing only.
 * It intentionally never stores or logs the submitted password text.
 */
#include <open.mp>

#define DIALOG_PROTOCOL_PROBE (65000)

main() {}

public OnGameModeInit()
{
    SetGameModeText("IRP Dialog Protocol Probe");
    return 1;
}

public OnPlayerConnect(playerid)
{
    ShowPlayerDialog(playerid, DIALOG_PROTOCOL_PROBE, DIALOG_STYLE_PASSWORD,
        "IndonesiaRoleplay - Client Probe",
        "Enter a disposable test value to verify the dialog response protocol.",
        "Submit", "Cancel");
    return 1;
}

public OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (dialogid != DIALOG_PROTOCOL_PROBE) return 0;

    // Log only metadata. Never log inputtext or the supplied test value.
    printf("[DIALOG_PROBE] player=%d response=%d listitem=%d input_length=%d",
        playerid, response, listitem, strlen(inputtext));
    SendClientMessage(playerid, 0x55D6BEFF, "DIALOG_PROBE_RESPONSE_RECEIVED");
    return 1;
}
