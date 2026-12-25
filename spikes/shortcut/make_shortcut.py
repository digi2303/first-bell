import plistlib
import sys
import uuid

TEXT_ID = str(uuid.uuid4()).upper()

actions = [
    {
        "WFWorkflowActionIdentifier": "is.workflow.actions.gettext",
        "WFWorkflowActionParameters": {"UUID": TEXT_ID, "WFTextActionText": "FIRSTBELL|1|probe\nEND\n"},
    },
    {
        "WFWorkflowActionIdentifier": "is.workflow.actions.documentpicker.save",
        "WFWorkflowActionParameters": {
            "UUID": str(uuid.uuid4()).upper(),
            "WFInput": {
                "Value": {"OutputName": "Text", "OutputUUID": TEXT_ID, "Type": "ActionOutput"},
                "WFSerializationType": "WFTextTokenAttachment",
            },
            "WFAskWhereToSave": False,
            "WFFileDestinationPath": "/FirstBellProbe/health.txt",
            "WFSaveFileOverwrite": True,
        },
    },
]

workflow = {
    "WFWorkflowMinimumClientVersion": 900,
    "WFWorkflowMinimumClientVersionString": "900",
    "WFWorkflowClientVersion": "1200",
    "WFWorkflowIcon": {"WFWorkflowIconStartColor": 463140863, "WFWorkflowIconGlyphNumber": 59511},
    "WFWorkflowImportQuestions": [],
    "WFWorkflowInputContentItemClasses": [],
    "WFWorkflowOutputContentItemClasses": [],
    "WFWorkflowTypes": [],
    "WFWorkflowHasShortcutInputVariables": False,
    "WFWorkflowActions": actions,
}

with open(sys.argv[1], "wb") as handle:
    plistlib.dump(workflow, handle, fmt=plistlib.FMT_BINARY)
