/*
 * Disposable client protocol probe.
 * This gamemode is for isolated localhost/CI testing only.
 * It intentionally never stores or logs submitted dialog text.
 */
#include <open.mp>

#define DIALOG_PROBE_PASSWORD (65000)
#define DIALOG_PROBE_INPUT    (65001)
#define DIALOG_PROBE_LIST     (65002)
#define DIALOG_PROBE_MSGBOX   (65003)

main() {}

public OnGameModeInit()
{
    SetGameModeText("IRP Dialog Protocol Probe");
    return 1;
}

stock ShowDialogProbe(playerid, dialogid)
{
    switch (dialogid)
    {
        case DIALOG_PROBE_PASSWORD:
        {
            ShowPlayerDialog(playerid, dialogid, DIALOG_STYLE_PASSWORD,
                "IRP Probe - Password",
                "Enter a disposable test value. Submitted text is never logged.",
                "Submit", "Cancel");
        }
        case DIALOG_PROBE_INPUT:
        {
            ShowPlayerDialog(playerid, dialogid, DIALOG_STYLE_INPUT,
                "IRP Probe - Input",
                "Use disposable test text, including an empty value or A|B.",
                "Submit", "Cancel");
        }
        case DIALOG_PROBE_LIST:
        {
            ShowPlayerDialog(playerid, dialogid, DIALOG_STYLE_LIST,
                "IRP Probe - List",
                "Bandung\nJakarta\nSurabaya",
                "Select", "Cancel");
        }
        case DIALOG_PROBE_MSGBOX:
        {
            ShowPlayerDialog(playerid, dialogid, DIALOG_STYLE_MSGBOX,
                "IRP Probe - Message",
                "Press the left button or ESC to test response mapping.",
                "Accept", "");
        }
    }
    return 1;
}

public OnPlayerConnect(playerid)
{
    ShowDialogProbe(playerid, DIALOG_PROBE_PASSWORD);
    return 1;
}

public OnPlayerCommandText(playerid, cmdtext[])
{
    if (!strcmp(cmdtext, "/probeinput", true))
        return ShowDialogProbe(playerid, DIALOG_PROBE_INPUT);
    if (!strcmp(cmdtext, "/probelist", true))
        return ShowDialogProbe(playerid, DIALOG_PROBE_LIST);
    if (!strcmp(cmdtext, "/probemsgbox", true))
        return ShowDialogProbe(playerid, DIALOG_PROBE_MSGBOX);
    if (!strcmp(cmdtext, "/probepassword", true))
        return ShowDialogProbe(playerid, DIALOG_PROBE_PASSWORD);
    return 0;
}

public OnDialogResponse(playerid, dialogid, response, listitem, inputtext[])
{
    if (dialogid != DIALOG_PROBE_PASSWORD
        && dialogid != DIALOG_PROBE_INPUT
        && dialogid != DIALOG_PROBE_LIST
        && dialogid != DIALOG_PROBE_MSGBOX) return 0;

    // Metadata only. Never log inputtext; never log password/test contents.
    printf("[DIALOG_PROBE] player=%d dialog=%d response=%d listitem=%d input_length=%d",
        playerid, dialogid, response, listitem, strlen(inputtext));

    new marker[128];
    format(marker, sizeof(marker),
        "DIALOG_PROBE_RESPONSE_RECEIVED id=%d response=%d listitem=%d length=%d",
        dialogid, response, listitem, strlen(inputtext));
    SendClientMessage(playerid, 0x55D6BEFF, marker);
    return 1;
}
