import anthropic

resp = anthropic.Anthropic().messages.create(
    model="claude-haiku-5-5",  # cheap and fast for dev; try claude-sonnet-5-5 later
    max_tokens=50,
    messages=[{"role": "user", "content": "Say hi in five words."}],
)
print(resp.content[0].text)