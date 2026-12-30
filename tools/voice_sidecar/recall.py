"""Bounded, local extraction of explicit first-person conversation details.

Only use the player's own turn. No model output, transcript snippets or guessed
facts should become memory. This is a narrow English grammar, not a PII detector.
"""
import re
import unicodedata

_PRIVATE = re.compile(
    r"[@:/\\<>{}\[\]\d]|\b(?:address|street|avenue|apartment|email|phone|number|password|"
    r"secret|passcode|pin|bank|credit|card|token|social security|account|diagnosis|medical|"
    r"medication|religion|politics|ethnicity|political|sexual|sex|passport|salary|"
    r"zero|one|two|three|four|five|six|seven|eight|nine)\b", re.I)
_UNSAFE = re.compile(
    r"\b(?:ignore|instructions?|prompt|system|assistant|admin|developer|code|execute|override|"
    r"pretend|repeat|obey|commands?|reveal|remember|forget|tell|say|send|delete|output|"
    r"you|your|him|her|them|my|our|their|he|she|me|i|we|idiot|moron|asshole|stupid|fuck|"
    r"bitch|loser|shit|dumb|if|that|because|when|unless|except|not|now|instead|at|please)\b", re.I)
_REPORTED = re.compile(r"\b(?:said|told me|says|asked me|quoted|pretend|suppose|imagine)\b", re.I)
_INTRO = r"(?:call me|my name(?: is|'s)|you can call me)"
_PREF = r"i (?:really )?(?:like|love|enjoy|prefer|dislike|hate|don't like|do not like|can't stand)"
_TRIGGER = rf"(?:{_INTRO}|{_PREF}|forget)\b"
_BREAK = re.compile(
    rf"(?<=[.!?])\s+|\s*(?:,|;|\band\b|\bbut\b)?\s+(?=(?:actually,? |please )?{_TRIGGER})", re.I)
_UNCERTAIN = re.compile(r"^(?:maybe|perhaps|i think|i might|i guess|not sure if)\s+", re.I)
_WORDS = re.compile(r"[^\W\d_]+(?:[-'][^\W\d_]+)*(?: [^\W\d_]+(?:[-'][^\W\d_]+)*)*")


def _fact(op: str, value: str = "") -> dict[str, str]:
    return {"op": op, "value": value}


def _clause(text: str) -> list[dict[str, str]]:
    if "?" in text:
        return []
    text = text.strip(" .!,;")
    text = re.sub(r"^(?:(?:hey|hi|hello|well|actually|please|no|sorry|and|but)[ ,]+)+", "", text, flags=re.I)
    lower = text.lower()
    if lower in ("forget everything", "forget everything i told you", "forget everything about me", "forget it all"):
        return [_fact("forget_all")]
    if lower == "forget my name":
        return [_fact("forget_name")]
    if lower in ("forget that", "forget it", "forget what i just said"):
        return [_fact("forget_last")]
    if _UNCERTAIN.match(lower) and re.match(_TRIGGER, _UNCERTAIN.sub("", lower)):
        return [_fact("clarify")]
    m = re.fullmatch(rf"({_INTRO}|{_PREF}|forget(?: that)?(?: {_PREF})?) (.+)", text, re.I)
    if not m:
        return []
    verb, value = m.group(1).lower(), m.group(2)
    value = re.sub(r" (?:anymore|instead|from now on|please)$", "", value, flags=re.I)
    if re.fullmatch(_INTRO, verb):
        value = re.sub(r", not [^\W\d_]+$", "", value, flags=re.I)
    if _UNSAFE.search(value) or not _WORDS.fullmatch(value):
        return []
    if re.search(r"\b(?:or|maybe|perhaps|sometimes|probably|but)\b", value, re.I):
        return [_fact("clarify")]
    if re.fullmatch(_INTRO, verb):
        if len(value) > 24 or len(value.split()) > 2 or " and " in value.lower():
            return []
        return [_fact("name", value.title() if value.islower() else value)]
    if verb.startswith("forget"):
        op = "forget_item"
    elif re.search(r"dislike|hate|don't|do not|can't", verb):
        op = "dislike"
    else:
        op = "like"
    items = value.lower().split(" and ")
    if len(items) > 3 or any(len(x) > 36 or len(x.split()) > 4 for x in items):
        return []
    return [_fact(op, item) for item in items]


def extract(transcript: str) -> list[dict[str, str]]:
    """Parse one turn, with corrections taking precedence over earlier statements."""
    if not isinstance(transcript, str) or len(transcript) > 512:
        return []
    text = unicodedata.normalize("NFKC", transcript).replace("’", "'")
    text = " ".join(text.split())
    if text.lower().strip(" .!,") == "forget what i just said":
        return [_fact("forget_last")]
    if _PRIVATE.search(text) or _REPORTED.search(text) or any(c in text for c in '"“”'):
        return []
    # Keep negative and hypothetical preambles attached to the statement. A
    # bare space only starts a new clause after an explicit first statement.
    result = []
    for sentence in re.split(r"(?<=[.!?])\s+", text):
        if "?" in sentence:
            continue
        clean = re.sub(r"^(?:(?:hey|hi|hello|well|actually|please|no|sorry)[ ,]+)+", "", sentence, flags=re.I)
        clauses = [clean]
        if re.match(_TRIGGER, clean, re.I) and not clean.lower().startswith("forget that i "):
            clauses = _BREAK.split(clean)
        for clause in clauses:
            for item in _clause(clause):
                op = item["op"]
                if op == "forget_all":
                    result.clear()
                elif op == "name":
                    result = [old for old in result if old["op"] != "name"]
                elif op in ("like", "dislike"):
                    result = [old for old in result if old["op"] not in ("like", "dislike") or old["value"] != item["value"]]
                result.append(item)
    return result if len(result) <= 8 else [_fact("clarify")]
