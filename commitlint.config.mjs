const assistantName = /\bcodex\b/i;
const assistantAttribution =
  /\b(?:co-authored-by|(?:generated|written|created|done|assisted)[ -]by)\s*:?\s*(?:an?\s+)?(?:ai\b|openai\b|chatgpt\b|claude\b|(?:github\s+)?copilot\b|gemini\b)/i;

const config = {
  extends: ["@commitlint/config-conventional"],
  plugins: [
    {
      rules: {
        "no-assistant-attribution": ({ raw }) => [
          !assistantName.test(raw) && !assistantAttribution.test(raw),
          "Describe the change without attributing it to a coding assistant.",
        ],
      },
    },
  ],
  rules: {
    "no-assistant-attribution": [2, "always"],
  },
};

export default config;
