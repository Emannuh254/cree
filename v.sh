#!/bin/bash

# =================================================================
# Aviator Predictor App Setup Script (Enhanced with Sign-up)
# This script creates all necessary files and folders in the
# current directory where it is run.
# =================================================================

echo "🚀 Starting Enhanced Aviator Predictor App Setup..."
echo "----------------------------------------------------"

# 1. Create directory structure in the current directory
echo "📁 Creating directory structure..."
mkdir -p public/{css,js,images} database
if [ $? -eq 0 ]; then
    echo "✅ Directories created successfully."
else
    echo "❌ Error: Failed to create directories. Please check permissions."
    exit 1
fi

# 2. Create package.json
echo "📄 Creating package.json..."
cat > package.json << 'EOF'
{
  "name": "aviator-predictor-app",
  "version": "1.0.0",
  "description": "Modern Aviator Predictor Full-Stack Application",
  "main": "index.js",
  "scripts": {
    "start": "node index.js",
    "dev": "nodemon index.js"
  },
  "dependencies": {
    "axios": "^1.6.0",
    "bcrypt": "^5.1.1",
    "cors": "^2.8.5",
    "dotenv": "^16.3.1",
    "express": "^4.18.2",
    "jsonwebtoken": "^9.0.2",
    "pg": "^8.11.3"
  },
  "devDependencies": {
    "nodemon": "^3.0.1"
  }
}
EOF
echo "✅ package.json created."

# 3. Create .env.example file
echo "📄 Creating .env.example file..."
cat > .env.example << 'EOF'
# Database Configuration
DATABASE_URL=postgresql://username:password@localhost:5432/aviator_db

# Lipana API Configuration
LIPANA_SECRET_KEY=lip_sk_live_..._your_secret_key_here

# JWT Secret
JWT_SECRET=your_jwt_secret_key_here

# Server Port
PORT=3000
EOF
echo "✅ .env.example created."

# 4. Create the backend server file (index.js)
echo "📄 Creating backend server (index.js)..."
cat > index.js << 'EOF'
const express = require('express');
const cors = require('cors');
const dotenv = require('dotenv');
const { Pool } = require('pg');
const axios = require('axios');
const path = require('path');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');

// Load environment variables
dotenv.config();

// Initialize Express app
const app = express();
const PORT = process.env.PORT || 3000;

// Middleware
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(express.static(path.join(__dirname, 'public')));

// Database connection
const pool = new Pool({
  connectionString: process.env.DATABASE_URL,
});

// Authentication middleware
const authenticateToken = (req, res, next) => {
  const authHeader = req.headers['authorization'];
  const token = authHeader && authHeader.split(' ')[1];
  
  if (!token) {
    return res.status(401).json({ success: false, message: 'Authentication required' });
  }
  
  jwt.verify(token, process.env.JWT_SECRET, (err, user) => {
    if (err) {
      return res.status(403).json({ success: false, message: 'Invalid or expired token' });
    }
    req.user = user;
    next();
  });
};

// --- API Routes ---

// User Registration
app.post('/api/register', async (req, res) => {
  const { email, password } = req.body;
  if (!email || !password) {
    return res.status(400).json({ success: false, message: 'Email and password are required' });
  }
  try {
    const userExists = await pool.query('SELECT id FROM users WHERE email = $1', [email]);
    if (userExists.rows.length > 0) {
      return res.status(409).json({ success: false, message: 'User already exists' });
    }
    
    // Hash password
    const saltRounds = 10;
    const hashedPassword = await bcrypt.hash(password, saltRounds);
    
    const newUser = await pool.query(
      'INSERT INTO users (email, password) VALUES ($1, $2) RETURNING id, email',
      [email, hashedPassword]
    );
    
    // Create JWT token
    const token = jwt.sign({ id: newUser.rows[0].id, email: newUser.rows[0].email }, process.env.JWT_SECRET, { expiresIn: '24h' });
    
    res.status(201).json({ 
      success: true, 
      message: 'User registered successfully', 
      user: { id: newUser.rows[0].id, email: newUser.rows[0].email },
      token
    });
  } catch (error) {
    console.error('Registration Error:', error);
    res.status(500).json({ success: false, message: 'Server error during registration' });
  }
});

// User Login
app.post('/api/login', async (req, res) => {
  const { email, password } = req.body;
  if (!email || !password) {
    return res.status(400).json({ success: false, message: 'Email and password are required' });
  }
  try {
    const user = await pool.query('SELECT id, email, password FROM users WHERE email = $1', [email]);
    if (user.rows.length === 0) {
      return res.status(401).json({ success: false, message: 'Invalid credentials' });
    }
    
    // Compare passwords
    const passwordMatch = await bcrypt.compare(password, user.rows[0].password);
    if (!passwordMatch) {
      return res.status(401).json({ success: false, message: 'Invalid credentials' });
    }
    
    // Create JWT token
    const token = jwt.sign({ id: user.rows[0].id, email: user.rows[0].email }, process.env.JWT_SECRET, { expiresIn: '24h' });
    
    res.status(200).json({ 
      success: true, 
      message: 'Login successful', 
      user: { id: user.rows[0].id, email: user.rows[0].email },
      token
    });
  } catch (error) {
    console.error('Login Error:', error);
    res.status(500).json({ success: false, message: 'Server error during login' });
  }
});

// Lipana STK Push
app.post('/api/stk-push', authenticateToken, async (req, res) => {
  const { phone, amount } = req.body;
  if (!phone || !amount) {
    return res.status(400).json({ success: false, message: 'Phone number and amount are required' });
  }
  if (!/^(\+254|254)/.test(phone)) {
    return res.status(400).json({ success: false, message: 'Invalid phone number format. Use +254XXXXXXXXX.' });
  }
  if (!process.env.LIPANA_SECRET_KEY) {
    return res.status(500).json({ success: false, message: 'Server is not configured for payments.' });
  }
  try {
    const response = await axios.post(
      'https://api.lipana.dev/v1/transactions/push-stk',
      { phone: phone, amount: parseInt(amount, 10) },
      {
        headers: {
          'x-api-key': process.env.LIPANA_SECRET_KEY,
          'Content-Type': 'application/json'
        }
      }
    );
    res.status(200).json({ success: true, data: response.data });
  } catch (error) {
    console.error('Lipana STK Push Error:', error.response ? error.response.data : error.message);
    res.status(500).json({ success: false, message: 'Failed to initiate payment. Please try again.' });
  }
});

// Serve the main HTML file for any other route
app.get('*', (req, res) => {
  res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Start server
app.listen(PORT, () => {
  console.log(`🚀 Server is running on http://localhost:${PORT}`);
});
EOF
echo "✅ index.js created."

# 5. Create database setup file
echo "📄 Creating database setup file..."
cat > database/setup.sql << 'EOF'
-- Create a database (run this command in your PostgreSQL terminal)
-- CREATE DATABASE aviator_db;

-- Connect to the new database
-- \c aviator_db

-- Create the users table
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
EOF
echo "✅ database/setup.sql created."

# 6. Create public HTML file with enhanced sign-up UI
echo "📄 Creating public HTML file with enhanced sign-up UI..."
cat > public/index.html << 'EOF'
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <title>Aviator Predictor</title>
    <link rel="stylesheet" href="css/style.css">
    <link rel="stylesheet" href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.4.0/css/all.min.css">
</head>
<body>
    <div class="app-container">
        <!-- Login/Signup Screen -->
        <div id="authScreen" class="screen active">
            <div class="auth-container">
                <!-- Coin Animation Background -->
                <div class="coin-container" id="coinContainer"></div>
                
                <div class="auth-content">
                    <div class="logo">
                        <i class="fas fa-plane-departure"></i>
                        <h1>Aviator Predictor</h1>
                        <p>v4.0</p>
                    </div>
                    
                    <!-- Tab Navigation -->
                    <div class="auth-tabs">
                        <button id="loginTab" class="tab-btn active">Sign In</button>
                        <button id="signupTab" class="tab-btn">Sign Up</button>
                    </div>
                    
                    <!-- Login Form -->
                    <div id="loginForm" class="auth-form active">
                        <form id="loginFormElement">
                            <div class="input-group">
                                <input type="email" id="loginEmail" placeholder="Enter Email" required>
                            </div>
                            <div class="input-group">
                                <input type="password" id="loginPassword" placeholder="Enter Password" required>
                            </div>
                            <button type="submit" class="btn-auth">Sign In</button>
                        </form>
                    </div>
                    
                    <!-- Signup Form -->
                    <div id="signupForm" class="auth-form">
                        <form id="signupFormElement">
                            <div class="input-group">
                                <input type="email" id="signupEmail" placeholder="Enter Email" required>
                            </div>
                            <div class="input-group">
                                <input type="password" id="signupPassword" placeholder="Enter Password" required>
                            </div>
                            <div class="input-group">
                                <input type="password" id="confirmPassword" placeholder="Confirm Password" required>
                            </div>
                            <button type="submit" class="btn-auth">Sign Up</button>
                        </form>
                    </div>
                    
                    <div class="auth-message" id="authMessage"></div>
                </div>
            </div>
        </div>
        
        <!-- Dashboard Screen -->
        <div id="dashboardScreen" class="screen">
            <div class="dashboard-header">
                <h1>Aviator Predictor</h1>
                <div class="header-actions">
                    <button id="transactionsBtn" class="btn-icon" title="Live Transactions">
                        <i class="fas fa-receipt"></i>
                    </button>
                    <button id="logoutBtn" class="btn-icon" title="Logout">
                        <i class="fas fa-right-from-bracket"></i>
                    </button>
                </div>
            </div>
            
            <div class="dashboard-content">
                <div class="predictor-container">
                    <div class="predictor-header">
                        <h2>Predictor</h2>
                        <span class="version">v12.0.5</span>
                    </div>
                    
                    <div class="graph-container">
                        <canvas id="aviatorCanvas"></canvas>
                        <div class="multiplier-display">1.00x</div>
                        <div class="airplane-icon">
                            <i class="fas fa-plane"></i>
                        </div>
                    </div>
                    
                    <button id="nextGameBtn" class="btn-next-game">NEXT GAME</button>
                </div>
                
                <div class="deposit-container">
                    <h2>Deposit to Predict</h2>
                    <div class="deposit-options">
                        <button class="deposit-btn" data-amount="50" data-duration="2">50 KSH</button>
                        <button class="deposit-btn" data-amount="100" data-duration="5">100 KSH</button>
                        <button class="deposit-btn" data-amount="250" data-duration="15">250 KSH</button>
                        <button class="deposit-btn" data-amount="700" data-duration="37">700 KSH</button>
                        <button class="deposit-btn" data-amount="1500" data-duration="70">1500 KSH</button>
                        <button class="deposit-btn" data-amount="5000" data-duration="300">5000 KSH</button>
                        <button class="deposit-btn" data-amount="10000" data-duration="43200">10000 KSH</button>
                    </div>
                </div>
                
                <div class="telegram-info">
                    <p><i class="fab fa-telegram"></i> Telegram: <span>@legit_aviator_predictor</span></p>
                </div>
            </div>
        </div>
        
        <!-- Transactions Modal -->
        <div id="transactionsModal" class="modal">
            <div class="modal-content">
                <div class="modal-header">
                    <h2>Live Transactions</h2>
                    <button id="closeTransactionsBtn" class="btn-close"><i class="fas fa-times"></i></button>
                </div>
                <div class="transactions-list"></div>
            </div>
        </div>
        
        <!-- Payment Modal -->
        <div id="paymentModal" class="modal">
            <div class="modal-content">
                <div class="modal-header">
                    <h2>Complete Payment</h2>
                    <button id="closePaymentBtn" class="btn-close"><i class="fas fa-times"></i></button>
                </div>
                <div class="payment-details">
                    <p>Amount: <span id="paymentAmount">50 KSH</span></p>
                    <p>Duration: <span id="paymentDuration">2 min</span></p>
                </div>
                <form id="paymentForm" class="payment-form">
                    <div class="input-group">
                        <input type="tel" id="phoneNumber" placeholder="Enter Phone Number (+254...)" required>
                    </div>
                    <button type="submit" class="btn-primary">Send STK Push</button>
                </form>
            </div>
        </div>
    </div>
    
    <script src="js/main.js"></script>
</body>
</html>
EOF
echo "✅ public/index.html created."

# 7. Create public CSS file with enhanced sign-up UI and coin animation
echo "📄 Creating public CSS file with enhanced sign-up UI and coin animation..."
cat > public/css/style.css << 'EOF'
/* --- Global Styles & Variables --- */
:root {
    --bg-primary: #0a0a0a;
    --bg-secondary: #1a1a1a;
    --bg-card: rgba(22, 22, 22, 0.8);
    --accent-red: #e94560;
    --accent-red-dark: #b73750;
    --accent-gold: #ffd700;
    --text-primary: #ffffff;
    --text-secondary: #b0b0b0;
    --border-color: rgba(233, 69, 96, 0.3);
}

* {
    margin: 0;
    padding: 0;
    box-sizing: border-box;
}

body {
    font-family: 'Inter', -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
    background-color: var(--bg-primary);
    color: var(--text-primary);
    line-height: 1.6;
    overflow-x: hidden;
}

.app-container {
    max-width: 100%;
    height: 100vh;
    overflow: hidden;
}

.screen {
    display: none;
    height: 100vh;
    overflow-y: auto;
}
.screen.active { display: block; }

/* --- Auth Screen (Login/Signup) --- */
.auth-container {
    position: relative;
    display: flex;
    flex-direction: column;
    justify-content: center;
    align-items: center;
    min-height: 100vh;
    padding: 1rem;
    background: radial-gradient(circle at center, var(--bg-secondary) 0%, var(--bg-primary) 100%);
    overflow: hidden;
}

/* Coin Animation */
.coin-container {
    position: absolute;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    overflow: hidden;
    z-index: 1;
    pointer-events: none;
}

.coin {
    position: absolute;
    width: 40px;
    height: 40px;
    background: linear-gradient(135deg, var(--accent-gold), #ffed4e);
    border-radius: 50%;
    display: flex;
    justify-content: center;
    align-items: center;
    box-shadow: 0 0 10px rgba(255, 215, 0, 0.5);
    animation: fall linear infinite;
    z-index: 1;
}

.coin::before {
    content: '$';
    color: var(--bg-primary);
    font-weight: bold;
    font-size: 20px;
}

@keyframes fall {
    0% {
        transform: translateY(-100px) rotate(0deg);
        opacity: 1;
    }
    100% {
        transform: translateY(calc(100vh + 100px)) rotate(360deg);
        opacity: 0.8;
    }
}

.auth-content {
    position: relative;
    z-index: 2;
    width: 100%;
    max-width: 400px;
    background: var(--bg-card);
    backdrop-filter: blur(10px);
    border: 1px solid var(--border-color);
    border-radius: 16px;
    padding: 2rem;
    box-shadow: 0 8px 32px rgba(0, 0, 0, 0.2);
}

.logo {
    text-align: center;
    margin-bottom: 2rem;
}
.logo i {
    font-size: 4rem;
    color: var(--accent-red);
    margin-bottom: 0.5rem;
    filter: drop-shadow(0 0 15px var(--accent-red));
}
.logo h1 {
    font-size: 2.5rem;
    font-weight: 700;
    color: var(--text-primary);
}
.logo p {
    color: var(--accent-red);
    font-weight: 600;
}

.auth-tabs {
    display: flex;
    margin-bottom: 1.5rem;
    border-bottom: 1px solid var(--border-color);
}

.tab-btn {
    flex: 1;
    padding: 1rem;
    background: none;
    border: none;
    color: var(--text-secondary);
    font-size: 1rem;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.3s ease;
    position: relative;
}

.tab-btn.active {
    color: var(--accent-red);
}

.tab-btn.active::after {
    content: '';
    position: absolute;
    bottom: -1px;
    left: 0;
    width: 100%;
    height: 2px;
    background: var(--accent-red);
}

.auth-form {
    display: none;
}
.auth-form.active { display: block; }

.input-group {
    margin-bottom: 1.5rem;
}
input {
    width: 100%;
    padding: 1.2rem;
    border: 1px solid var(--border-color);
    border-radius: 12px;
    background: var(--bg-primary);
    color: var(--text-primary);
    font-size: 1rem;
    transition: all 0.3s ease;
}
input::placeholder { color: var(--text-secondary); }
input:focus {
    outline: none;
    border-color: var(--accent-red);
    box-shadow: 0 0 0 3px rgba(233, 69, 96, 0.2);
}

.btn-auth {
    width: 100%;
    padding: 1.2rem;
    border: none;
    border-radius: 12px;
    background: linear-gradient(135deg, var(--accent-red), var(--accent-red-dark));
    color: var(--text-primary);
    font-size: 1.1rem;
    font-weight: 600;
    cursor: pointer;
    transition: transform 0.2s ease, box-shadow 0.2s ease;
    text-transform: uppercase;
    letter-spacing: 1px;
}
.btn-auth:hover {
    transform: translateY(-3px);
    box-shadow: 0 10px 20px rgba(233, 69, 96, 0.3);
}

.auth-message {
    margin-top: 1rem;
    padding: 0.8rem;
    border-radius: 8px;
    text-align: center;
    font-size: 0.9rem;
    display: none;
}
.auth-message.error {
    background: rgba(233, 69, 96, 0.2);
    color: var(--accent-red);
    border: 1px solid rgba(233, 69, 96, 0.3);
}
.auth-message.success {
    background: rgba(76, 175, 80, 0.2);
    color: #4caf50;
    border: 1px solid rgba(76, 175, 80, 0.3);
}

/* --- Dashboard Screen --- */
.dashboard-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 1rem 1.5rem;
    background-color: var(--bg-secondary);
    border-bottom: 1px solid var(--border-color);
}
.dashboard-header h1 {
    font-size: 1.8rem;
    color: var(--accent-red);
}

.header-actions {
    display: flex;
    gap: 1rem;
}
.btn-icon {
    width: 45px;
    height: 45px;
    border-radius: 50%;
    border: 1px solid var(--border-color);
    background: var(--bg-card);
    color: var(--accent-red);
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    transition: all 0.3s ease;
}
.btn-icon:hover {
    background: var(--accent-red);
    color: var(--text-primary);
}

.dashboard-content {
    padding: 1.5rem;
    display: flex;
    flex-direction: column;
    gap: 1.5rem;
    background: linear-gradient(to bottom, var(--bg-primary), var(--bg-secondary));
    min-height: calc(100vh - 73px);
}

.predictor-container, .deposit-container, .telegram-info {
    background: var(--bg-card);
    backdrop-filter: blur(10px);
    border: 1px solid var(--border-color);
    border-radius: 16px;
    padding: 1.5rem;
    box-shadow: 0 8px 32px rgba(0, 0, 0, 0.2);
}

.predictor-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 1rem;
}
.predictor-header h2 {
    font-size: 1.7rem;
    color: var(--text-primary);
}
.version {
    color: var(--accent-red);
    font-weight: 600;
}

.graph-container {
    position: relative;
    width: 100%;
    height: 350px;
    background: var(--bg-primary);
    border-radius: 12px;
    overflow: hidden;
    margin-bottom: 1.5rem;
}
#aviatorCanvas {
    width: 100%;
    height: 100%;
    filter: blur(2px);
}
.multiplier-display {
    position: absolute;
    top: 20px;
    left: 20px;
    font-size: 2.5rem;
    font-weight: bold;
    color: var(--accent-red);
    filter: blur(1px);
    text-shadow: 0 0 10px var(--accent-red);
}
.airplane-icon {
    position: absolute;
    top: 50%;
    left: 50%;
    transform: translate(-50%, -50%);
    font-size: 2rem;
    color: var(--accent-red);
    filter: blur(1px);
    transition: all 0.1s linear;
}

.btn-next-game {
    width: 100%;
    padding: 1.2rem;
    border: none;
    border-radius: 12px;
    background: linear-gradient(135deg, var(--accent-red), var(--accent-red-dark));
    color: var(--text-primary);
    font-size: 1.1rem;
    font-weight: 600;
    cursor: pointer;
    transition: transform 0.2s ease, box-shadow 0.2s ease;
    text-transform: uppercase;
    letter-spacing: 1px;
}
.btn-next-game:hover {
    transform: translateY(-3px);
    box-shadow: 0 10px 20px rgba(233, 69, 96, 0.3);
}

.deposit-container h2 {
    margin-bottom: 1.5rem;
    font-size: 1.5rem;
    color: var(--text-primary);
    text-align: center;
}
.deposit-options {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
    gap: 1rem;
}
.deposit-btn {
    padding: 1.2rem;
    border: 1px solid var(--border-color);
    border-radius: 12px;
    background: var(--bg-primary);
    color: var(--text-primary);
    font-weight: 600;
    cursor: pointer;
    transition: all 0.3s ease;
}
.deposit-btn:hover {
    background: var(--accent-red);
    color: var(--text-primary);
    transform: translateY(-2px);
}

.telegram-info {
    text-align: center;
    color: var(--text-secondary);
}
.telegram-info i {
    color: var(--accent-red);
}
.telegram-info span {
    font-weight: 600;
    color: var(--text-primary);
}

/* --- Modals --- */
.modal {
    display: none;
    position: fixed;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    background-color: rgba(0, 0, 0, 0.7);
    z-index: 1000;
    align-items: center;
    justify-content: center;
}
.modal.active { display: flex; }

.modal-content {
    background: var(--bg-card);
    border: 1px solid var(--border-color);
    border-radius: 16px;
    width: 90%;
    max-width: 500px;
    max-height: 80vh;
    overflow-y: auto;
    box-shadow: 0 15px 35px rgba(0, 0, 0, 0.5);
}
.modal-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 1.5rem;
    border-bottom: 1px solid var(--border-color);
}
.modal-header h2 {
    font-size: 1.5rem;
    color: var(--text-primary);
}
.btn-close {
    background: none;
    border: none;
    color: var(--text-secondary);
    font-size: 1.5rem;
    cursor: pointer;
    transition: color 0.3s ease;
}
.btn-close:hover { color: var(--accent-red); }

.transactions-list {
    padding: 1.5rem;
    max-height: 400px;
    overflow-y: auto;
}
.transaction-item {
    display: flex;
    justify-content: space-between;
    padding: 1rem;
    margin-bottom: 0.8rem;
    background: var(--bg-primary);
    border-radius: 10px;
    border: 1px solid var(--border-color);
    animation: fadeIn 0.5s ease;
}
.transaction-item .phone { color: var(--accent-red); font-weight: 600; }
.transaction-item .amount { color: #4caf50; font-weight: 600; }

.payment-details {
    padding: 1.5rem;
    border-bottom: 1px solid var(--border-color);
}
.payment-details p {
    margin-bottom: 0.8rem;
    font-size: 1.1rem;
}
.payment-details span {
    color: var(--accent-red);
    font-weight: 600;
}
.payment-form {
    padding: 1.5rem;
}
.btn-primary {
    width: 100%;
    padding: 1.2rem;
    border: none;
    border-radius: 12px;
    background: linear-gradient(135deg, var(--accent-red), var(--accent-red-dark));
    color: var(--text-primary);
    font-size: 1.1rem;
    font-weight: 600;
    cursor: pointer;
    transition: transform 0.2s ease, box-shadow 0.2s ease;
}
.btn-primary:hover {
    transform: translateY(-3px);
    box-shadow: 0 10px 20px rgba(233, 69, 96, 0.3);
}

/* --- Animations & Responsive --- */
@keyframes fadeIn {
    from { opacity: 0; transform: translateY(10px); }
    to { opacity: 1; transform: translateY(0); }
}

@media (max-width: 768px) {
    .deposit-options {
        grid-template-columns: repeat(auto-fit, minmax(120px, 1fr));
    }
}
EOF
echo "✅ public/css/style.css created."

# 8. Create public JavaScript file with sign-up functionality
echo "📄 Creating public JavaScript file with sign-up functionality..."
cat > public/js/main.js << 'EOF'
document.addEventListener('DOMContentLoaded', function() {
    // DOM Elements
    const authScreen = document.getElementById('authScreen');
    const dashboardScreen = document.getElementById('dashboardScreen');
    const loginTab = document.getElementById('loginTab');
    const signupTab = document.getElementById('signupTab');
    const loginForm = document.getElementById('loginForm');
    const signupForm = document.getElementById('signupForm');
    const loginFormElement = document.getElementById('loginFormElement');
    const signupFormElement = document.getElementById('signupFormElement');
    const authMessage = document.getElementById('authMessage');
    const logoutBtn = document.getElementById('logoutBtn');
    const transactionsBtn = document.getElementById('transactionsBtn');
    const closeTransactionsBtn = document.getElementById('closeTransactionsBtn');
    const transactionsModal = document.getElementById('transactionsModal');
    const transactionsList = document.querySelector('.transactions-list');
    const depositBtns = document.querySelectorAll('.deposit-btn');
    const paymentModal = document.getElementById('paymentModal');
    const closePaymentBtn = document.getElementById('closePaymentBtn');
    const paymentForm = document.getElementById('paymentForm');
    const paymentAmount = document.getElementById('paymentAmount');
    const paymentDuration = document.getElementById('paymentDuration');
    const phoneNumber = document.getElementById('phoneNumber');
    const nextGameBtn = document.getElementById('nextGameBtn');
    
    // Graph Elements
    const canvas = document.getElementById('aviatorCanvas');
    const ctx = canvas.getContext('2d');
    const multiplierDisplay = document.querySelector('.multiplier-display');
    const airplaneIcon = document.querySelector('.airplane-icon');

    // --- Initial Setup ---
    function resizeCanvas() {
        canvas.width = canvas.offsetWidth;
        canvas.height = canvas.offsetHeight;
    }
    resizeCanvas();
    window.addEventListener('resize', resizeCanvas);

    // Initialize coin animation
    createCoinAnimation();

    // Check if user is logged in on page load
    const token = localStorage.getItem('token');
    if (token) {
        showDashboard();
    }

    // --- Screen Management ---
    function showDashboard() {
        authScreen.classList.remove('active');
        dashboardScreen.classList.add('active');
        startAnimation();
        startTransactionUpdates();
    }
    function showAuth() {
        dashboardScreen.classList.remove('active');
        authScreen.classList.add('active');
        stopAnimation();
        stopTransactionUpdates();
    }

    // --- Tab Switching ---
    loginTab.addEventListener('click', function() {
        loginTab.classList.add('active');
        signupTab.classList.remove('active');
        loginForm.classList.add('active');
        signupForm.classList.remove('active');
        hideAuthMessage();
    });

    signupTab.addEventListener('click', function() {
        signupTab.classList.add('active');
        loginTab.classList.remove('active');
        signupForm.classList.add('active');
        loginForm.classList.remove('active');
        hideAuthMessage();
    });

    // --- Auth Message Helper ---
    function showAuthMessage(message, isError = false) {
        authMessage.textContent = message;
        authMessage.className = 'auth-message ' + (isError ? 'error' : 'success');
        authMessage.style.display = 'block';
    }

    function hideAuthMessage() {
        authMessage.style.display = 'none';
    }

    // --- Sign Up ---
    signupFormElement.addEventListener('submit', async function(e) {
        e.preventDefault();
        const email = document.getElementById('signupEmail').value;
        const password = document.getElementById('signupPassword').value;
        const confirmPassword = document.getElementById('confirmPassword').value;
        
        // Validation
        if (password !== confirmPassword) {
            showAuthMessage('Passwords do not match', true);
            return;
        }
        
        if (password.length < 6) {
            showAuthMessage('Password must be at least 6 characters', true);
            return;
        }
        
        try {
            const response = await fetch('/api/register', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ email, password })
            });
            const result = await response.json();
            if (result.success) {
                localStorage.setItem('token', result.token);
                localStorage.setItem('user', JSON.stringify(result.user));
                showAuthMessage('Registration successful! Redirecting...', false);
                setTimeout(() => {
                    showDashboard();
                }, 1500);
            } else {
                showAuthMessage(result.message || 'Registration failed', true);
            }
        } catch (error) {
            console.error('Registration error:', error);
            showAuthMessage('An error occurred during registration', true);
        }
    });

    // --- Login ---
    loginFormElement.addEventListener('submit', async function(e) {
        e.preventDefault();
        const email = document.getElementById('loginEmail').value;
        const password = document.getElementById('loginPassword').value;
        
        try {
            const response = await fetch('/api/login', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ email, password })
            });
            const result = await response.json();
            if (result.success) {
                localStorage.setItem('token', result.token);
                localStorage.setItem('user', JSON.stringify(result.user));
                showAuthMessage('Login successful! Redirecting...', false);
                setTimeout(() => {
                    showDashboard();
                }, 1500);
            } else {
                showAuthMessage(result.message || 'Login failed', true);
            }
        } catch (error) {
            console.error('Login error:', error);
            showAuthMessage('An error occurred during login', true);
        }
    });

    // --- Logout ---
    logoutBtn.addEventListener('click', function() {
        localStorage.removeItem('token');
        localStorage.removeItem('user');
        showAuth();
    });

    // --- Modal Handlers ---
    transactionsBtn.addEventListener('click', () => transactionsModal.classList.add('active'));
    closeTransactionsBtn.addEventListener('click', () => transactionsModal.classList.remove('active'));
    closePaymentBtn.addEventListener('click', () => paymentModal.classList.remove('active'));

    depositBtns.forEach(btn => {
        btn.addEventListener('click', function() {
            paymentAmount.textContent = `${this.dataset.amount} KSH`;
            const durationNum = parseInt(this.dataset.duration);
            let durationText = durationNum < 60 ? `${durationNum} minutes` : durationNum < 1440 ? `${Math.floor(durationNum / 60)} hours` : 'Monthly';
            paymentDuration.textContent = durationText;
            paymentModal.classList.add('active');
        });
    });

    paymentForm.addEventListener('submit', async function(e) {
        e.preventDefault();
        const phone = phoneNumber.value;
        const amount = paymentAmount.textContent.replace(' KSH', '');
        const token = localStorage.getItem('token');
        
        if (!phone) { 
            showAuthMessage('Please enter a valid phone number', true);
            return; 
        }
        
        const submitBtn = e.target.querySelector('button[type="submit"]');
        submitBtn.disabled = true;
        submitBtn.textContent = 'Sending...';

        try {
            const response = await fetch('/api/stk-push', {
                method: 'POST',
                headers: { 
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${token}`
                },
                body: JSON.stringify({ phone, amount })
            });
            const result = await response.json();
            if (result.success) {
                alert(`STK push sent to ${phone}! Please check your phone.`);
                paymentModal.classList.remove('active');
                paymentForm.reset();
            } else {
                alert(`Payment failed: ${result.message}`);
            }
        } catch (error) {
            console.error('STK Push error:', error);
            alert('An error occurred while initiating the payment.');
        } finally {
            submitBtn.disabled = false;
            submitBtn.textContent = 'Send STK Push';
        }
    });

    nextGameBtn.addEventListener('click', resetAnimation);

    // --- Animation Logic ---
    let animationId, currentMultiplier = 1.00, targetMultiplier = 1.00, animationProgress = 0, transactionInterval;
    
    function generateNewTarget() {
        targetMultiplier = 1.00 + Math.random() * 77.00;
        animationProgress = 0;
    }
    function easeInOutQuad(t) { return t < 0.5 ? 2 * t * t : -1 + (4 - 2 * t) * t; }
    
    function animate() {
        ctx.clearRect(0, 0, canvas.width, canvas.height);
        ctx.strokeStyle = 'rgba(233, 69, 96, 0.1)'; ctx.lineWidth = 1;
        for (let x = 0; x <= canvas.width; x += 50) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, canvas.height); ctx.stroke(); }
        for (let y = 0; y <= canvas.height; y += 50) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(canvas.width, y); ctx.stroke(); }
        
        animationProgress += 0.01;
        if (animationProgress >= 1) { currentMultiplier = targetMultiplier; generateNewTarget(); }
        else { currentMultiplier = 1.00 + (targetMultiplier - 1.00) * easeInOutQuad(animationProgress); }
        
        multiplierDisplay.textContent = currentMultiplier.toFixed(2) + 'x';
        
        ctx.beginPath(); ctx.strokeStyle = '#e94560'; ctx.lineWidth = 3; ctx.filter = 'blur(1px)';
        for (let x = 0; x <= canvas.width; x++) { const y = canvas.height - (x * currentMultiplier / 10); if (y < 0) break; if (x === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y); }
        ctx.stroke();
        
        const planeX = Math.min(canvas.width * 0.8, canvas.width * currentMultiplier / 10);
        const planeY = Math.max(20, canvas.height - (planeX * currentMultiplier / 10));
        airplaneIcon.style.left = `${planeX}px`; airplaneIcon.style.top = `${planeY}px`;
        animationId = requestAnimationFrame(animate);
    }
    function startAnimation() { generateNewTarget(); animate(); }
    function stopAnimation() { cancelAnimationFrame(animationId); }
    function resetAnimation() { currentMultiplier = 1.00; generateNewTarget(); }

    // --- Live Transactions ---
    function generateTransaction() {
        const phonePrefix = '+254'; const randomPhone = Math.floor(Math.random() * 900000000) + 100000000;
        const phoneNumber = phonePrefix + randomPhone; const randomAmount = Math.floor(Math.random() * 80000) + 1000;
        return { phone: phoneNumber, amount: randomAmount };
    }
    function addTransaction() {
        const transaction = generateTransaction();
        const transactionItem = document.createElement('div'); transactionItem.className = 'transaction-item';
        transactionItem.innerHTML = `<div class="phone">${transaction.phone.substring(0, 7)}*** won</div><div class="amount">${transaction.amount} KSH</div>`;
        transactionsList.insertBefore(transactionItem, transactionsList.firstChild);
        while (transactionsList.children.length > 10) { transactionsList.removeChild(transactionsList.lastChild); }
    }
    function startTransactionUpdates() { for (let i = 0; i < 5; i++) { addTransaction(); } transactionInterval = setInterval(addTransaction, 4000); }
    function stopTransactionUpdates() { clearInterval(transactionInterval); transactionsList.innerHTML = ''; }

    // --- Coin Animation ---
    function createCoinAnimation() {
        const coinContainer = document.getElementById('coinContainer');
        const coinCount = 15;
        
        for (let i = 0; i < coinCount; i++) {
            createCoin();
        }
        
        function createCoin() {
            const coin = document.createElement('div');
            coin.className = 'coin';
            
            // Random position
            const leftPosition = Math.random() * 100;
            coin.style.left = `${leftPosition}%`;
            
            // Random animation duration
            const duration = Math.random() * 5 + 5;
            coin.style.animationDuration = `${duration}s`;
            
            // Random animation delay
            const delay = Math.random() * 5;
            coin.style.animationDelay = `${delay}s`;
            
            // Random size
            const size = Math.random() * 20 + 30;
            coin.style.width = `${size}px`;
            coin.style.height = `${size}px`;
            
            coinContainer.appendChild(coin);
            
            // Remove coin after animation completes and create a new one
            setTimeout(() => {
                coin.remove();
                createCoin();
            }, (duration + delay) * 1000);
        }
    }
});
EOF
echo "✅ public/js/main.js created."

# --- Final Instructions ---
echo "----------------------------------------------------"
echo "🎉 Enhanced Setup Complete!"
echo "----------------------------------------------------"
echo "Next steps to run the application:"
echo ""
echo "1. Install Node.js dependencies:"
echo "   npm install"
echo ""
echo "2. Set up your environment variables:"
echo "   - Copy '.env.example' to a new file named '.env'"
echo "   - Fill in your DATABASE_URL, LIPANA_SECRET_KEY, and JWT_SECRET in the .env file"
echo ""
echo "3. Set up your PostgreSQL database:"
echo "   - Create a database (e.g., 'aviator_db')"
echo "   - Run the SQL commands from 'database/setup.sql' to create the 'users' table"
echo ""
echo "4. Start the application server:"
echo "   npm start"
echo ""
echo "5. Open your browser and go to:"
echo "   http://localhost:3000"
echo ""
echo "New Features Added:"
echo "- Enhanced sign-up UI with tabbed interface"
echo "- Animated money coins falling from top to bottom"
echo "- Secure password hashing with bcrypt"
echo "- JWT authentication for secure API access"
echo "- Improved error handling and user feedback"
echo "----------------------------------------------------"

chmod +x "$0"
