# Project Specification: AI-Powered Support Ticketing Web App

## 1. Tech Stack & Architecture
Build a full-stack customer support ticketing web application with the following stack:
- **Frontend:** Vue 3 (Composition API, `<script setup>`), Vite, Vue Router, Pinia (state management), Axios, and Tailwind CSS.
- **Backend:** Python 3.11+, Flask, Flask-SQLAlchemy, Flask-Migrate, Flask-JWT-Extended, Flask-CORS.
- **Database:** PostgreSQL.
- **AI Integration:** Google Gemini API (`google-genai`) or OpenAI API (`openai`) via a clean service wrapper with a fallback mock mode if no API key is provided.

---

## 2. User Roles & Authentication
Implement JWT-based authentication (`POST /api/auth/register`, `POST /api/auth/login`, `GET /api/auth/me`) supporting two roles:
1. **`customer`**: Can submit new tickets, view only their own tickets, and post public replies to their threads.
2. **`agent`**: Can view all tickets across the system, filter queues, update ticket states/priorities/assignees, post public replies, post private internal notes, and use AI drafting tools.

---

## 3. Core Data Models (PostgreSQL / SQLAlchemy)

### `User`
- `id`: Integer, Primary Key
- `email`: String (Unique, Indexed, Required)
- `password_hash`: String (Required)
- `full_name`: String (Required)
- `role`: Enum/String (`customer`, `agent`), default `customer`
- `created_at`: DateTime (UTC)

### `Ticket`
- `id`: Integer, Primary Key
- `ticket_number`: String (Unique, e.g., `TCK-1001`)
- `subject`: String (Required)
- `category`: String (`Billing`, `Technical`, `Account`, `Feature Request`, `General`)
- `status`: String (`Open`, `In Progress`, `Pending`, `Resolved`, `Closed`), default `Open`
- `priority`: String (`Low`, `Medium`, `High`, `Urgent`), default `Medium`
- `sentiment`: String (`Positive`, `Neutral`, `Negative`), nullable
- `ai_summary`: Text, nullable
- `ai_draft_reply`: Text, nullable
- `customer_id`: ForeignKey (`users.id`), Required
- `assigned_agent_id`: ForeignKey (`users.id`), Nullable
- `created_at`: DateTime (UTC)
- `updated_at`: DateTime (UTC, auto-update)

### `Message`
- `id`: Integer, Primary Key
- `ticket_id`: ForeignKey (`tickets.id`), Required
- `sender_id`: ForeignKey (`users.id`), Required
- `body`: Text (Required)
- `is_internal_note`: Boolean, default `False` (Hidden from `customer` role)
- `created_at`: DateTime (UTC)

---

## 4. Backend API Endpoints (Flask)

### Auth
- `POST /api/auth/register` — Create user and return JWT.
- `POST /api/auth/login` — Validate credentials and return JWT + user profile.

### Tickets
- `GET /api/tickets` — List tickets.
  - If `customer`: return only tickets where `customer_id == current_user.id`.
  - If `agent`: return all tickets, supporting query params `?status=`, `?priority=`, `?search=`, and `?assigned_to=`.
- `POST /api/tickets` — Create a new ticket + initial message body. Automatically triggers `ai_service.analyze_ticket()` to populate `priority`, `sentiment`, `ai_summary`, and `ai_draft_reply`.
- `GET /api/tickets/<id>` — Fetch single ticket details + chronological `messages`. Filter out `is_internal_note == True` if requester is a `customer`.
- `PATCH /api/tickets/<id>` — Agent-only. Update `status`, `priority`, or `assigned_agent_id`.

### Messages & AI Copilot
- `POST /api/tickets/<id>/messages` — Add a message (`body`, `is_internal_note`).
  - If a `customer` replies to a `Pending` or `Resolved` ticket, automatically switch status back to `Open`.
  - If an `agent` sends a public reply to an `Open` ticket, automatically switch status to `In Progress` or `Pending`.
- `POST /api/tickets/<id>/ai-draft` — Agent-only. Re-reads the entire ticket conversation history and generates an updated `ai_draft_reply`.

---

## 5. AI Service Specification (`backend/services/ai_service.py`)
Create a modular service with two functions:
1. **`analyze_new_ticket(subject: str, description: str) -> dict`**
   - Prompts the LLM to return strict JSON with:
     - `priority`: One of `Low`, `Medium`, `High`, `Urgent`
     - `sentiment`: One of `Positive`, `Neutral`, `Negative`
     - `ai_summary`: A concise 1-sentence summary for the support agent
     - `ai_draft_reply`: A helpful, empathetic first-response draft
2. **`generate_followup_draft(ticket: Ticket, messages: list[Message]) -> str`**
   - Feeds the full conversation thread (excluding or clearly labeling internal notes) to the LLM to draft the next agent response.
3. Include clean error handling and a deterministic fallback response if `LLM_API_KEY` is missing in `.env`.

---

## 6. Frontend UI & Views (Vue 3 + Tailwind CSS)

### 1. `LoginView.vue` (`/login`)
- Clean card layout with Login / Register toggle.
- Include "Quick Demo Login" buttons for **1-Click Agent Login** and **1-Click Customer Login** for easy testing.

### 2. `CustomerPortalView.vue` (`/portal`)
- Top navbar with app logo, user email, and logout button.
- Two-column layout:
  - **Left:** "Submit a Support Request" form (`subject`, `category`, `description`).
  - **Right:** List of customer's tickets with status badges, timestamps, and click-to-open conversation modal or detail view where customers can read replies and send follow-up messages.

### 3. `AgentWorkspaceView.vue` (`/agent`)
- Modern **3-Pane Helpdesk Layout** (`h-screen overflow-hidden`):
  - **Left Pane (Ticket Queue):** Search bar, status filter tabs (`Open`, `In Progress`, `Pending`, `Resolved`, `All`), and scrollable ticket list showing ticket number, color-coded priority badge, subject, customer name, and relative time.
  - **Center Pane (Conversation & Composer):**
    - Header with ticket subject, number, and a quick "Mark Resolved" button.
    - Scrollable message thread distinguishing Customer bubbles (white), Agent Public Replies (indigo tint), and Internal Notes (amber/yellow box with lock icon).
    - **AI Suggested Reply Banner** above the composer displaying `ticket.ai_draft_reply` with an **"Insert Draft"** button and a **"Regenerate"** button.
    - Reply composer with tabs to switch between **Public Reply** and **Internal Note**.
  - **Right Pane (Properties & AI Insights):**
    - Dropdowns to immediately `PATCH` `Status`, `Priority`, and `Assigned Agent`.
    - **AI Triage Card** displaying `sentiment` badge and `ai_summary`.

---

## 7. Folder Structure & Setup Deliverables
Generate the complete codebase following this exact structure:
```text
support-ticketing-ai/
├── backend/
│   ├── app.py
│   ├── config.py
│   ├── models.py
│   ├── routes/
│   │   ├── auth.py
│   │   └── tickets.py
│   ├── services/
│   │   └── ai_service.py
│   ├── seed.py
│   ├── requirements.txt
│   └── .env.example
└── frontend/
    ├── index.html
    ├── package.json
    ├── vite.config.js
    ├── tailwind.config.js
    └── src/
        ├── main.js
        ├── App.vue
        ├── router/index.js
        ├── stores/auth.js
        ├── stores/tickets.js
        ├── api/axios.js
        └── views/
            ├── LoginView.vue
            ├── CustomerPortalView.vue
            └── AgentWorkspaceView.vue
```

### Additional Requirements
- Write `backend/seed.py` to populate PostgreSQL with 2 agents (`sarah@support.com`, `david@support.com`), 2 customers (`alex@client.com`, `claire@client.com`), and 5 realistic tickets across different statuses and priorities.
- Provide step-by-step terminal commands at the end to create the PostgreSQL database, install dependencies, run `seed.py`, and start both Flask and Vite servers.
