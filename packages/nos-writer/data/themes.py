#!/usr/bin/env python3
"""Writes the two nOS color themes for code. Colors are picked to stay readable on our backgrounds."""
import json, sys

def theme(name, c):
    bold, slant = {"bold": True}, {"italic": True}
    s = lambda color, **more: {"text-color": color, "selected-text-color": "#16181c", **more}
    styles = {
        "Normal": s(c["ink"]), "Keyword": s(c["purple"], **bold), "Function": s(c["blue"]), "Variable": s(c["teal"]), "ControlFlow": s(c["purple"], **bold),
        "Operator": s(c["ink"]), "BuiltIn": s(c["teal"]), "Extension": s(c["blue"]), "Preprocessor": s(c["orange"]), "Attribute": s(c["blue"]),
        "Char": s(c["green"]), "SpecialChar": s(c["orange"]), "String": s(c["green"]), "VerbatimString": s(c["green"]), "SpecialString": s(c["green"]),
        "Import": s(c["orange"]), "DataType": s(c["teal"]), "DecVal": s(c["orange"]), "BaseN": s(c["orange"]), "Float": s(c["orange"]), "Constant": s(c["orange"]),
        "Comment": s(c["soft"], **slant), "Documentation": s(c["soft"]), "Annotation": s(c["orange"]), "CommentVar": s(c["soft"], **bold), "RegionMarker": s(c["blue"]),
        "Information": s(c["blue"]), "Warning": s(c["orange"], **bold), "Alert": s(c["red"], **bold), "Others": s(c["teal"]), "Error": s(c["red"], underline=True)}
    back = ["BackgroundColor", "CodeFolding", "BracketMatching", "CurrentLine", "IconBorder", "IndentationLine", "LineNumbers", "CurrentLineNumber", "MarkBookmark", "MarkBreakpointActive",
            "MarkBreakpointReached", "MarkBreakpointDisabled", "MarkExecution", "MarkWarning", "MarkError", "ModifiedLines", "ReplaceHighlight", "SavedLines", "SearchHighlight",
            "TextSelection", "Separator", "SpellChecking", "TabMarker", "TemplateBackground", "TemplatePlaceholder", "TemplateFocusedPlaceholder", "TemplateReadOnlyPlaceholder", "WordWrapMarker"]
    return {"metadata": {"name": name, "revision": 1}, "text-styles": styles, "editor-colors": {k: c["card"] for k in back}}

LIGHT = dict(card="#ffffff", ink="#26282e", soft="#646873", purple="#7345c9", blue="#1f5fbf", teal="#007a6c", green="#1d7a4c", orange="#9a5a00", red="#c2402c")
DARK = dict(card="#32353c", ink="#f3f4f6", soft="#a8adb9", purple="#c9b0ff", blue="#8fc2ff", teal="#4fd6c6", green="#7fdcae", orange="#ffc46b", red="#ff9d8d")
for name, c in (("nOS Light", LIGHT), ("nOS Dark", DARK)):
    with open(f"{sys.argv[1]}/{name.lower().replace(' ', '-')}.theme", "w") as f:
        json.dump(theme(name, c), f, indent=1)
