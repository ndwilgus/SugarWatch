"""Claude API prices, for per-request cost logging.

Source: https://platform.claude.com/docs/en/about-claude/pricing
Prices change. Re-check the page and update CHECKED_ON when you do.

All prices are US dollars per million tokens.

The table is keyed by display name ("Claude Haiku 5.5") because the pricing page
lists display names, not API IDs. model_display_name() turns whatever ID a
response reports (an alias or a dated snapshot) into its display name with one
Models API call per model, cached for the life of the process.
"""

from functools import lru_cache

import anthropic

CHECKED_ON = "2026-12-03"


def _p(inp, write_5m, write_1h, read, out):
    return {"in": inp, "write_5m": write_5m, "write_1h": write_1h, "read": read, "out": out}


#                          input  5m write  1h write  cache hit  output
PRICES = {
    # Current
    "Claude Fable 5.2":   _p(8,    10,      16,      0.20,      40),
    "Claude Opus 5.5":    _p(4,    5,       8,       0.20,      20),
    "Claude Sonnet 5.5":  _p(2,    2.50,    4,       0.10,      10),
    "Claude Haiku 5.5":   _p(0.10, 0.125,   0.20,    0.01,      0.50),  # prompts <=100K, see LONG_PROMPT_TIERS
    "Claude Mythos 5.2":  _p(8,    10,      16,      0.20,      40),
    # Earlier 5.x
    "Claude Fable 5.1":   _p(10,   12.50,   20,      0.25,      50),
    "Claude Mythos 5.1":  _p(10,   12.50,   20,      0.25,      50),
    "Claude Fable 5":     _p(10,   12.50,   20,      1,         50),
    "Claude Mythos 5":    _p(10,   12.50,   20,      1,         50),
    "Claude Opus 5":      _p(5,    6.25,    10,      0.50,      25),
    "Claude Sonnet 5":    _p(2,    2.50,    4,       0.20,      10),
    # 4.x
    "Claude Opus 4.8":    _p(5,    6.25,    10,      0.50,      25),
    "Claude Opus 4.7":    _p(5,    6.25,    10,      0.50,      25),
    "Claude Opus 4.6":    _p(5,    6.25,    10,      0.50,      25),
    "Claude Opus 4.5":    _p(5,    6.25,    10,      0.50,      25),
    "Claude Sonnet 4.6":  _p(3,    3.75,    6,       0.30,      15),
    "Claude Haiku 4.5":   _p(1,    1.25,    2,       0.10,      5),
    # Legacy
    "Claude Opus 4.1":    _p(15,   18.75,   30,      1.50,      75),
    "Claude Opus 4":      _p(15,   18.75,   30,      1.50,      75),
    "Claude Sonnet 4.5":  _p(3,    3.75,    6,       0.30,      15),
    "Claude Sonnet 4":    _p(3,    3.75,    6,       0.30,      15),
}

# Haiku 5.5 charges more for long prompts. "Prompt length" counts all input
# tokens, including cache reads and writes, and each request is priced on its own.
LONG_PROMPT_TIERS = {
    "Claude Haiku 5.5": (100_000, _p(0.50, 0.625, 1, 0.05, 2.50)),
}

# Requests with inference_geo="us" cost 1.1x on Claude 4.6 and later models.
US_GEO_MULTIPLIER = 1.1
NO_GEO_PREMIUM = {
    "Claude Opus 4.5", "Claude Opus 4.1", "Claude Opus 4",
    "Claude Sonnet 4.5", "Claude Sonnet 4", "Claude Haiku 4.5",
}


@lru_cache(maxsize=None)
def model_display_name(model_id: str) -> str | None:
    """Resolve an API model ID (alias or snapshot) to its display name. None if unknown."""
    try:
        return anthropic.Anthropic().models.retrieve(model_id).display_name
    except anthropic.APIError:
        return None


def cost_usd(model_id: str, usage) -> float | None:
    """Dollar cost of one Messages API response, from its usage block.

    Returns None for a model that isn't in PRICES, so a missing price shows up
    as a blank in the logs instead of a wrong number.
    Thinking tokens are already included in usage.output_tokens.
    """
    name = model_display_name(model_id)
    if name not in PRICES:
        return None

    uncached = usage.input_tokens or 0
    cache_read = getattr(usage, "cache_read_input_tokens", 0) or 0

    # Split cache writes into 5-minute and 1-hour when the response breaks them out.
    creation = getattr(usage, "cache_creation", None)
    if creation is not None:
        write_5m = getattr(creation, "ephemeral_5m_input_tokens", 0) or 0
        write_1h = getattr(creation, "ephemeral_1h_input_tokens", 0) or 0
    else:
        write_5m = getattr(usage, "cache_creation_input_tokens", 0) or 0
        write_1h = 0

    price = PRICES[name]
    tier = LONG_PROMPT_TIERS.get(name)
    if tier and uncached + cache_read + write_5m + write_1h > tier[0]:
        price = tier[1]

    dollars = (
        uncached * price["in"]
        + write_5m * price["write_5m"]
        + write_1h * price["write_1h"]
        + cache_read * price["read"]
        + (usage.output_tokens or 0) * price["out"]
    ) / 1_000_000

    if getattr(usage, "inference_geo", None) == "us" and name not in NO_GEO_PREMIUM:
        dollars *= US_GEO_MULTIPLIER

    return round(dollars, 6)
