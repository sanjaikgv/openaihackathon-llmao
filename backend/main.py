from __future__ import annotations

import os
import re
from pathlib import Path
from typing import Any, Dict, List

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

try:
    from openai import OpenAI
except ImportError:  # pragma: no cover
    OpenAI = None  # type: ignore


class Message(BaseModel):
    role: str = Field(pattern="^(user|assistant)$")
    content: str


class AdviseRequest(BaseModel):
    question: str
    history: List[Message] = Field(default_factory=list)


class AdviseResponse(BaseModel):
    answer: str
    sources: List[str]


ROOT_DIR = Path(__file__).resolve().parents[1]
SKILLS_DIR = ROOT_DIR / "skills"
MODEL_NAME = os.getenv("OPENAI_MODEL", "gpt-4.1-mini")

KEYWORD_MAP: Dict[str, List[str]] = {
    "cs_core_courses.md": [
        "cs",
        "core",
        "course",
        "courses",
        "prereq",
        "prerequisites",
        "machine learning",
        "ml",
        "data structures",
        "algorithms",
        "systems",
    ],
    "grading_policy.md": [
        "gpa",
        "grade",
        "grading",
        "plus minus",
        "q-drop",
        "q drop",
        "withdraw",
        "easy grade",
        "hard grader",
    ],
    "advisor_tips.md": [
        "advisor",
        "advice",
        "graduation",
        "requirements",
        "plan",
        "schedule",
        "semester",
        "workload",
    ],
}

DEFAULT_SKILLS = ["advisor_tips.md", "grading_policy.md", "cs_core_courses.md"]

app = FastAPI(title="Academic Copilot Backend", version="0.1.0")
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


def extract_keywords(question: str) -> List[str]:
    lowered = question.lower()
    course_codes = [
        f"{m.group(1)} {m.group(2)}"
        for m in re.finditer(r"\b([a-z]{2,4})\s*[- ]?([0-9]{3}[a-z]?)\b", lowered)
    ]

    topical = []
    hints = [
        "machine learning",
        "easy grade",
        "workload",
        "gpa",
        "prereq",
        "graduation",
        "advisor",
        "systems",
        "algorithms",
    ]
    for hint in hints:
        if hint in lowered:
            topical.append(hint)

    tokens = re.findall(r"[a-z0-9\-]+", lowered)
    return list(dict.fromkeys(course_codes + topical + tokens))


def select_skill_files(keywords: List[str]) -> List[Path]:
    matches: List[str] = []
    joined = " ".join(keywords)

    for filename, filename_keywords in KEYWORD_MAP.items():
        if any(k in joined for k in filename_keywords):
            matches.append(filename)

    if not matches:
        matches = DEFAULT_SKILLS

    paths: List[Path] = []
    for filename in matches:
        path = SKILLS_DIR / filename
        if path.exists():
            paths.append(path)

    if not paths:
        raise HTTPException(status_code=500, detail="No matching skill files found in /skills")

    return paths


def build_system_prompt(skill_contents: Dict[str, str]) -> str:
    sections = [
        "You are an academic advising assistant.",
        "Use only the provided skill context when possible.",
        "If data is demo-only, clearly mark it as demo guidance.",
        "Answer with practical, concise advising guidance and cite relevant skill files.",
    ]

    sections.append("\n=== Skill Context ===")
    for name, content in skill_contents.items():
        sections.append(f"\n--- {name} ---\n{content}")

    return "\n".join(sections)


def call_openai(system_prompt: str, question: str, history: List[Message]) -> str:
    api_key = os.getenv("OPENAI_API_KEY")
    if not api_key:
        raise HTTPException(status_code=500, detail="OPENAI_API_KEY is not set")

    if OpenAI is None:
        raise HTTPException(status_code=500, detail="openai package is not installed")

    client = OpenAI(api_key=api_key)

    messages: List[Dict[str, str]] = [{"role": "system", "content": system_prompt}]
    for msg in history[-12:]:
        messages.append({"role": msg.role, "content": msg.content})
    messages.append({"role": "user", "content": question})

    response = client.chat.completions.create(
        model=MODEL_NAME,
        messages=messages,
        temperature=0.2,
    )

    answer = (response.choices[0].message.content or "").strip()
    if not answer:
        raise HTTPException(status_code=502, detail="Empty response from OpenAI")

    return answer


@app.post("/api/advise", response_model=AdviseResponse)
def advise(payload: AdviseRequest) -> AdviseResponse:
    question = payload.question.strip()
    if not question:
        raise HTTPException(status_code=400, detail="Question cannot be empty")

    keywords = extract_keywords(question)
    skill_files = select_skill_files(keywords)

    skill_contents: Dict[str, str] = {}
    for path in skill_files:
        skill_contents[path.name] = path.read_text(encoding="utf-8", errors="ignore")

    system_prompt = build_system_prompt(skill_contents=skill_contents)
    answer = call_openai(system_prompt=system_prompt, question=question, history=payload.history)

    return AdviseResponse(answer=answer, sources=[p.name for p in skill_files])


@app.get("/api/health")
def health() -> Dict[str, Any]:
    return {
        "ok": True,
        "skills_dir": str(SKILLS_DIR),
        "model": MODEL_NAME,
        "loaded_skill_files": [p.name for p in SKILLS_DIR.glob("*.md") if p.is_file()],
    }
