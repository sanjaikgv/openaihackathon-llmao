"use client";

import { FormEvent, useMemo, useState } from "react";
import ReactMarkdown from "react-markdown";

type Message = {
  role: "user" | "assistant";
  content: string;
  sources?: string[];
};

const STARTERS = [
  "What core CS classes should I take after intro programming?",
  "How should I balance workload and GPA goals this semester?",
  "Give me advisor-style tips to avoid graduation delays."
];

export default function Page() {
  const [history, setHistory] = useState<Message[]>([]);
  const [question, setQuestion] = useState("");
  const [loading, setLoading] = useState(false);

  const canSend = useMemo(() => question.trim().length > 0 && !loading, [question, loading]);

  async function sendQuery(nextQuestion: string) {
    const trimmed = nextQuestion.trim();
    if (!trimmed || loading) {
      return;
    }

    const userMsg: Message = { role: "user", content: trimmed };
    const nextHistory = [...history, userMsg];
    setHistory(nextHistory);
    setQuestion("");
    setLoading(true);

    try {
      const res = await fetch("http://localhost:8000/api/advise", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          question: trimmed,
          history: nextHistory.map((m) => ({ role: m.role, content: m.content }))
        })
      });

      if (!res.ok) {
        throw new Error(`Backend returned ${res.status}`);
      }

      const data: { answer: string; sources: string[] } = await res.json();
      setHistory((prev) => [
        ...prev,
        { role: "assistant", content: data.answer ?? "No answer returned.", sources: data.sources ?? [] }
      ]);
    } catch (err) {
      const message = err instanceof Error ? err.message : "Unknown error";
      setHistory((prev) => [
        ...prev,
        {
          role: "assistant",
          content:
            `I couldn't reach the advisor backend.\n\n` +
            `- Error: ${message}\n` +
            `- Expected backend URL: http://localhost:8000/api/advise`
        }
      ]);
    } finally {
      setLoading(false);
    }
  }

  function onSubmit(e: FormEvent) {
    e.preventDefault();
    void sendQuery(question);
  }

  return (
    <main>
      <div className="chat-shell">
        <div className="header">
          <h1>AI Academic Copilot</h1>
          <p>Ask advising questions using the local skill-based knowledge base.</p>
          {history.length === 0 ? (
            <div className="suggestions">
              {STARTERS.map((q) => (
                <button key={q} onClick={() => void sendQuery(q)}>
                  {q}
                </button>
              ))}
            </div>
          ) : null}
        </div>

        <div className="thread">
          {history.map((msg, idx) => (
            <div className={`message ${msg.role}`} key={`${msg.role}-${idx}`}>
              <div className="role">{msg.role}</div>
              <ReactMarkdown>{msg.content}</ReactMarkdown>
              {msg.role === "assistant" && msg.sources && msg.sources.length > 0 ? (
                <div className="sources">Sources: {msg.sources.join(", ")}</div>
              ) : null}
            </div>
          ))}
          {loading ? <div className="thinking">Thinking...</div> : null}
        </div>

        <form className="composer" onSubmit={onSubmit}>
          <textarea
            value={question}
            onChange={(e) => setQuestion(e.target.value)}
            placeholder="Ask about workload, GPA patterns, prerequisites, or planning strategy..."
          />
          <button disabled={!canSend} type="submit">
            Send
          </button>
        </form>
      </div>
    </main>
  );
}
