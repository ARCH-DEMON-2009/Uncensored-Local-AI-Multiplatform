# Render Deployment Guide for Portable AI Flutter App

## 1. Flutter Web Frontend Deployment

### Create a Web AI Service on Render
1. Go to https://render.com and create a new Web Service
2. Connect your GitHub repository
3. Configure the service:

**Build Command:**
```
flutter pub get
flutter build web --release
```

**Start Command:**
```
npx serve build/web -l $PORT
```

**Environment Variables:**
- `FLUTTER_BASE_HREF: "/"` (set automatically if using custom domain)
- `REMOTE_AI_BASE_URL: "https://your-ai-service.onrender.com"` (your AI model server URL)
- `REMOTE_MODE: "true"` (enables remote model mode in the app)

### Docker Deployment (Alternative)
If you prefer Docker on Render:

1. Create a Docker Web Service
2. Use the Dockerfile in the `render/` directory
3. Or create your own Dockerfile based on the render/Dockerfile

## 2. AI Model Server Deployment

You need to deploy a separate AI model server on Render (or any cloud provider). This server will host the uncensored LLMs and provide the API endpoint.

### Option A: Python Flask/FastAPI Server

Create a `server.py` or similar:

```python
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
import uvicorn

app = FastAPI(title="Portable AI Remote API")

# Enable CORS for all origins (Flutter web needs this)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Health check endpoint
@app.get("/healthz")
async def health():
    return {"status": "ok", "ready": True}

# Models endpoint
@app.get("/v1/models")
async def list_models():
    return {
        "object": "list",
        "data": [
            {"id": "gemma-2-2b-abliterated", "object": "model", "created": 0, "owned_by": "uncensored-local-ai"},
            # Add more models as needed
        ]
    }

# Chat completions endpoint (OpenAI-compatible)
@app.post("/v1/chat/completions")
async def chat_completions(request: Request):
    # Parse the request body
    body = await request.json()
    messages = body.get("messages", [])
    temperature = body.get("temperature", 0.7)
    
    # TODO: Integrate with actual GGUF model inference
    # For now, return a mock response
    return {
        "id": "chatcmpl-123",
        "object": "chat.completion",
        "created": 1234567890,
        "model": "remote-model",
        "choices": [
            {
                "index": 0,
                "message": {"role": "assistant", "content": "This is a remote model response."},
                "finish_reason": "stop"
            }
        ],
        "usage": {
            "prompt_tokens": len(str(messages)),
            "completion_tokens": 10,
            "total_tokens": len(str(messages)) + 10
        }
    }

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
```

### Option B: Node.js/Express Server

Create a `server.js`:

```javascript
const express = require('express');
const app = express();
const port = process.env.PORT || 8080;

app.use(cors());
app.use(express.json());

app.get('/healthz', (req, res) => {
  res.json({ status: 'ok', ready: true });
});

app.get('/v1/models', (req, res) => {
  res.json({
    object: 'list',
    data: [
      { id: 'gemma-2-2b-abliterated', object: 'model', created: 0, owned_by: 'uncensored-local-ai' }
    ]
  });
});

app.post('/v1/chat/completions', (req, res) => {
  const { messages, temperature } = req.body;
  // TODO: Integrate with actual model inference
  res.json({
    id: 'chatcmpl-123',
    object: 'chat.completion',
    created: Math.floor(Date.now() / 1000),
    model: 'remote-model',
    choices: [
      {
        index: 0,
        message: { role: 'assistant', content: 'This is a remote model response.' },
        finish_reason: 'stop'
      }
    ],
    usage: {
      prompt_tokens: messages?.length || 0,
      completion_tokens: 10,
      total_tokens: (messages?.length || 0) + 10
    }
  });
});

app.listen(port, () => {
  console.log(`AI Server running on port ${port}`);
});
```

## 3. Deployment Steps

### Step 1: Deploy Flutter Web to Render
1. Create new Web Service on Render
2. GitHub repository connection
3. Build Command: `flutter pub get && flutter build web --release`
4. Start Command: `npx serve build/web -l $PORT`
5. Add Environment Variable: `REMOTE_AI_BASE_URL=https://your-ai-service.onrender.com`
6. Add Environment Variable: `REMOTE_MODE=true`

### Step 2: Deploy AI Model Server on Render
1. Create new Web Service (Python or Node.js)
2. Use the server code above as your code source
3. Set PORT environment variable (Render provides this automatically)
4. No additional env vars needed for basic setup

### Step 3: Configure the App
The app will automatically use the remote AI server when:
- `REMOTE_MODE` is set to `"true"` 
- `REMOTE_AI_BASE_URL` is set to your AI server URL

The Flutter app's `LlmService.loadModel()` method will connect to `{REMOTE_AI_BASE_URL}/v1/chat/completions` for all generation requests.

## 4. Model Management

### Adding Models to Your AI Server
Update your AI server's `/v1/models` endpoint to include the models you want to make available. You can add:

- Gemma 2 2B models
- Llama 3 models  
- Phi-3 models
- Any other GGUF-compatible models

### Model Configuration
The AI server should support the OpenAI-compatible API format that the Flutter app expects:
- `POST /v1/chat/completions` with `messages` and `temperature` fields
- `GET /v1/models` returning list of available models
- `GET /healthz` for health checks

## 5. Cost Considerations

### Flutter Web on Render
- Free tier available (build minutes limited)
- Starter plan: $7/month for always-on web service

### AI Model Server
- **Important**: Running actual GGUF model inference requires GPU or CPU hosting
- CPU-only inference: Smaller models (2B-7B parameters) are feasible
- GPU inference: Larger models (8B+ parameters) with better performance
- Consider starting with a smaller model (Gemma 2 2B at 1.6 GB) for testing
- Costs vary by provider (Render, Railway, Heroku, etc.)

## 6. Troubleshooting

### Common Issues

1. **Connection refused** - Verify `REMOTE_AI_BASE_URL` is correct and AI server is running
2. **CORS errors** - Ensure AI server has CORS enabled for all origins
3. **Model not found** - Check `/v1/models` endpoint returns correct model IDs
4. **Generation timeout** - Model inference may take time; increase timeout if needed
5. **Build failures** - Ensure Flutter SDK and dependencies are properly installed

### Debug Mode
Set `REMOTE_MODE: "true"` and check the console logs in Render dashboard for API response details.

## 7. Security Considerations

- The app currently allows all origins (`*`) for CORS - restrict this for production
- Consider adding API keys or authentication to your AI server endpoint
- Model files and inference code should not expose system prompts or sensitive instructions
- Monitor usage to prevent abuse of your AI service
