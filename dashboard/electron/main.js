/**
 * EcommerceDB Dashboard - Electron shell
 * =========================================
 * Wraps the existing React dashboard in a native desktop window and
 * launches the FastAPI backend automatically, so the whole thing runs as
 * one program instead of "open two terminals and a browser tab."
 *
 * On startup:
 *   1. Spawns `python3 -m uvicorn main:app` in ../backend as a child process
 *   2. Polls http://127.0.0.1:8000/api/health until the backend responds
 *   3. Opens a window loading the built frontend (../frontend/dist/index.html)
 *   4. Kills the backend process when the window closes
 */

const { app, BrowserWindow } = require('electron')
const { spawn } = require('child_process')
const path = require('path')
const http = require('http')

// Hardcoded path to python3, since Electron's spawned child processes don't
// always inherit the same PATH as an interactive terminal shell. Find yours
// with `which python3` if this ever needs to change.
const PYTHON_PATH = '/home/steve/miniconda3/bin/python3'

let backendProcess = null
let mainWindow = null

function startBackend() {
  const backendDir = path.join(__dirname, '..', 'backend')

  backendProcess = spawn(PYTHON_PATH, ['-m', 'uvicorn', 'main:app', '--host', '127.0.0.1', '--port', '8000'], {
    cwd: backendDir,
  })

  backendProcess.stdout.on('data', (data) => {
    console.log(`[backend] ${data}`.trim())
  })

  backendProcess.stderr.on('data', (data) => {
    // uvicorn logs its normal startup messages to stderr, so this isn't
    // necessarily an error -- just surfaced for visibility during development.
    console.log(`[backend] ${data}`.trim())
  })

  backendProcess.on('error', (err) => {
    console.error('Failed to start backend process:', err.message)
    console.error('Is python3 on your PATH, and are the backend dependencies installed?')
  })
}

function waitForBackend(retriesLeft = 30) {
  return new Promise((resolve, reject) => {
    const attempt = () => {
      const req = http.get('http://127.0.0.1:8000/api/health', (res) => {
        if (res.statusCode === 200) {
          resolve()
        } else {
          retry()
        }
      })
      req.on('error', retry)
    }

    const retry = () => {
      if (retriesLeft <= 0) {
        reject(new Error('Backend did not become ready in time. Check the terminal for errors.'))
        return
      }
      retriesLeft -= 1
      setTimeout(attempt, 500)
    }

    attempt()
  })
}

async function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1200,
    height: 800,
    title: 'EcommerceDB Dashboard',
    webPreferences: {
      contextIsolation: true,
    },
  })

  try {
    await waitForBackend()
  } catch (err) {
    console.error(err.message)
    // Load anyway -- each tab's own error handling will show a clear
    // "couldn't load" message rather than a blank window.
  }

  const frontendPath = path.join(__dirname, '..', 'frontend', 'dist', 'index.html')
  mainWindow.loadFile(frontendPath)

  mainWindow.on('closed', () => {
    mainWindow = null
  })
}

app.whenReady().then(() => {
  startBackend()
  createWindow()

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow()
  })
})

function killBackend() {
  if (backendProcess) {
    backendProcess.kill()
    backendProcess = null
  }
}

app.on('window-all-closed', () => {
  killBackend()
  if (process.platform !== 'darwin') app.quit()
})

app.on('before-quit', killBackend)
