from fastapi import FastAPI

app = FastAPI()

@app.get("/")
def home():
    return {
        "message": "AI DevOps Assistant Running"
    }

@app.get("/ask")
def ask_ai(question: str):

    return {
        "answer": f"Terraform is Infrastructure as Code. You asked: {question}"
    }