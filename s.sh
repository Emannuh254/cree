#!/bin/bash

# =================================================================
# Aviator Predictor App Setup Script (Fixed Version with UI Updates)
# This script creates all necessary files and folders in the
# current directory where it is run.
# =================================================================

echo "🚀 Starting Fixed Aviator Predictor App Setup with UI Updates..."
echo "----------------------------------------------------"

# 1. Create directory structure in the current directory
echo "📁 Creating directory structure..."
mkdir -p public/{css,js,images,videos} database logs
if [ $? -eq 0 ]; then
    echo "✅ Directories created successfully."
else
    echo "❌ Error: Failed to create directories. Please check permissions."
    exit 1
fi

# 2. Create package.json (without installing dependencies)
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

# Debug Mode
DEBUG=true
EOF
echo "✅ .env.example created."

# 4. Create the backend server file (index.js) with enhanced logging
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
const fs = require('fs');

// Load environment variables
dotenv.config();

// Initialize Express app
const app = express();
const PORT = process.env.PORT || 3000;

// Create logs directory if it doesn't exist
const logsDir = path.join(__dirname, 'logs');
if (!fs.existsSync(logsDir)) {
    fs.mkdirSync(logsDir);
}

// Logger function
const logger = (level, message, data = null) => {
    const timestamp = new Date().toISOString();
    const logEntry = {
        timestamp,
        level,
        message,
        data
    };
    
    // Log to console
    console.log(`[${timestamp}] ${level.toUpperCase()}: ${message}`, data || '');
    
    // Log to file
    const logFile = path.join(logsDir, 'app.log');
    fs.appendFileSync(logFile, JSON.stringify(logEntry) + '\n');
};

// Middleware
app.use(cors());
app.use(express.json());
app.use(express.urlencoded({ extended: true }));
app.use(express.static(path.join(__dirname, 'public')));

// Database connection with error handling
const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
});

// Test database connection
pool.connect((err, client, release) => {
    if (err) {
        logger('error', 'Database connection failed', { error: err.message });
        return console.error('Error acquiring client', err.stack);
    }
    logger('info', 'Database connected successfully');
    release();
});

// Authentication middleware
const authenticateToken = (req, res, next) => {
    logger('debug', 'Authenticating token', { path: req.path });
    
    const authHeader = req.headers['authorization'];
    const token = authHeader && authHeader.split(' ')[1];
    
    if (!token) {
        logger('warn', 'No token provided', { path: req.path });
        return res.status(401).json({ success: false, message: 'Authentication required' });
    }
    
    jwt.verify(token, process.env.JWT_SECRET, (err, user) => {
        if (err) {
            logger('error', 'Token verification failed', { error: err.message });
            return res.status(403).json({ success: false, message: 'Invalid or expired token' });
        }
        logger('debug', 'Token verified successfully', { userId: user.id });
        req.user = user;
        next();
    });
};

// --- API Routes ---

// User Registration
app.post('/api/register', async (req, res) => {
    const { email, password } = req.body;
    logger('info', 'Registration attempt', { email });
    
    if (!email || !password) {
        logger('warn', 'Registration missing fields', { email: !!email, password: !!password });
        return res.status(400).json({ success: false, message: 'Email and password are required' });
    }
    
    try {
        const userExists = await pool.query('SELECT id FROM users WHERE email = $1', [email]);
        if (userExists.rows.length > 0) {
            logger('warn', 'Registration failed - user exists', { email });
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
        
        logger('info', 'Registration successful', { userId: newUser.rows[0].id, email });
        
        res.status(201).json({ 
            success: true, 
            message: 'User registered successfully', 
            user: { id: newUser.rows[0].id, email: newUser.rows[0].email },
            token
        });
    } catch (error) {
        logger('error', 'Registration error', { error: error.message, stack: error.stack });
        res.status(500).json({ success: false, message: 'Server error during registration' });
    }
});

// User Login
app.post('/api/login', async (req, res) => {
    const { email, password } = req.body;
    logger('info', 'Login attempt', { email });
    
    if (!email || !password) {
        logger('warn', 'Login missing fields', { email: !!email, password: !!password });
        return res.status(400).json({ success: false, message: 'Email and password are required' });
    }
    
    try {
        const user = await pool.query('SELECT id, email, password FROM users WHERE email = $1', [email]);
        if (user.rows.length === 0) {
            logger('warn', 'Login failed - user not found', { email });
            return res.status(401).json({ success: false, message: 'Invalid credentials' });
        }
        
        // Compare passwords
        const passwordMatch = await bcrypt.compare(password, user.rows[0].password);
        if (!passwordMatch) {
            logger('warn', 'Login failed - incorrect password', { email });
            return res.status(401).json({ success: false, message: 'Invalid credentials' });
        }
        
        // Create JWT token
        const token = jwt.sign({ id: user.rows[0].id, email: user.rows[0].email }, process.env.JWT_SECRET, { expiresIn: '24h' });
        
        logger('info', 'Login successful', { userId: user.rows[0].id, email });
        
        res.status(200).json({ 
            success: true, 
            message: 'Login successful', 
            user: { id: user.rows[0].id, email: user.rows[0].email },
            token
        });
    } catch (error) {
        logger('error', 'Login error', { error: error.message, stack: error.stack });
        res.status(500).json({ success: false, message: 'Server error during login' });
    }
});

// Lipana STK Push
app.post('/api/stk-push', authenticateToken, async (req, res) => {
    const { phoneNumber, amount } = req.body;
    const phone = '+254' + phoneNumber;
    
    logger('info', 'STK Push attempt', { userId: req.user.id, phone, amount });
    
    if (!phoneNumber) {
        logger('warn', 'STK Push missing phone number');
        return res.status(400).json({ success: false, message: 'Phone number is required' });
    }
    
    if (!amount || amount <= 0) {
        logger('warn', 'STK Push invalid amount', { amount });
        return res.status(400).json({ success: false, message: 'Valid amount is required' });
    }
    
    if (!process.env.LIPANA_SECRET_KEY) {
        logger('error', 'STK Push missing Lipana secret key');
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
        logger('info', 'STK Push successful', { phone, amount, response: response.data });
        res.status(200).json({ success: true, data: response.data });
    } catch (error) {
        logger('error', 'STK Push error', { error: error.message, response: error.response?.data });
        
        // Provide more specific error messages based on the response
        let errorMessage = 'Failed to initiate payment. Please try again.';
        
        if (error.response) {
            // The request was made and the server responded with a status code
            // that falls out of the range of 2xx
            if (error.response.data && error.response.data.message) {
                errorMessage = error.response.data.message;
            } else if (error.response.status === 400) {
                errorMessage = 'Invalid phone number or amount. Please check your details and try again.';
            } else if (error.response.status === 401) {
                errorMessage = 'Payment service authentication failed. Please contact support.';
            } else if (error.response.status === 403) {
                errorMessage = 'Payment service access forbidden. Please contact support.';
            } else if (error.response.status >= 500) {
                errorMessage = 'Payment service is currently unavailable. Please try again later.';
            }
        } else if (error.request) {
            // The request was made but no response was received
            errorMessage = 'Could not connect to payment service. Please check your internet connection and try again.';
        }
        
        res.status(500).json({ success: false, message: errorMessage });
    }
});

// Serve the main HTML file for any other route
app.get('*', (req, res) => {
    logger('debug', 'Serving index.html', { path: req.path });
    res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Start server
app.listen(PORT, () => {
    logger('info', `Server started successfully`, { port: PORT, environment: process.env.NODE_ENV || 'development' });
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

# 6. Create public HTML file with modern UI (Fixed)
echo "📄 Creating public HTML file with modern UI (Fixed)..."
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
                <div class="auth-content">
                    <div class="logo">
                        <div class="aviator-logo">
                            <!-- Airplane logo instead of profile picture -->
                            <div class="airplane-logo">
                                <img src="https://z-cdn-media.chatglm.cn/files/8203491a-897c-47a1-8849-ac0d8050ada7.jpg?auth_key=1866148203-b9b371dd5f3c4c0f9a3ebe284ef988c5-0-35366775c7fa42e48f324c40c3e9d940" alt="Aviator Logo" class="logo-image">
                            </div>
                            <div class="logo-text">
                                <h1>Aviator</h1>
                                <span>Predictor</span>
                            </div>
                        </div>
                        <p class="version">v4.0</p>
                    </div>
                    
                    <!-- Tab Navigation -->
                    <div class="auth-tabs">
                        <button id="loginTab" class="tab-btn active">
                            <i class="fas fa-sign-in-alt"></i>
                            Sign In
                        </button>
                        <button id="signupTab" class="tab-btn">
                            <i class="fas fa-user-plus"></i>
                            Sign Up
                        </button>
                    </div>
                    
                    <!-- Login Form -->
                    <div id="loginForm" class="auth-form active">
                        <form id="loginFormElement">
                            <div class="input-group">
                                <i class="fas fa-envelope input-icon"></i>
                                <input type="email" id="loginEmail" placeholder="Enter your email" required>
                                <span class="input-border"></span>
                            </div>
                            <div class="input-group">
                                <i class="fas fa-lock input-icon"></i>
                                <input type="password" id="loginPassword" placeholder="Enter your password" required>
                                <span class="input-border"></span>
                            </div>
                            <button type="submit" class="btn-auth">
                                <span class="btn-text">Sign In</span>
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </form>
                    </div>
                    
                    <!-- Signup Form -->
                    <div id="signupForm" class="auth-form">
                        <form id="signupFormElement">
                            <div class="input-group">
                                <i class="fas fa-envelope input-icon"></i>
                                <input type="email" id="signupEmail" placeholder="Enter your email" required>
                                <span class="input-border"></span>
                            </div>
                            <div class="input-group">
                                <i class="fas fa-lock input-icon"></i>
                                <input type="password" id="signupPassword" placeholder="Create password" required>
                                <span class="input-border"></span>
                            </div>
                            <div class="input-group">
                                <i class="fas fa-lock input-icon"></i>
                                <input type="password" id="confirmPassword" placeholder="Confirm password" required>
                                <span class="input-border"></span>
                            </div>
                            <button type="submit" class="btn-auth">
                                <span class="btn-text">Sign Up</span>
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </form>
                    </div>
                    
                    <div class="auth-message" id="authMessage"></div>
                </div>
            </div>
        </div>
        
        <!-- Dashboard Screen -->
        <div id="dashboardScreen" class="screen">
            <div class="dashboard-header">
                <div class="menu-button-container">
                    <button id="menuButton" class="menu-button">
                        <i class="fas fa-bars"></i>
                    </button>
                    <div id="menuDropdown" class="menu-dropdown">
                        <button id="paymentMenuBtn" class="menu-item">
                            <i class="fas fa-credit-card"></i>
                            Payment
                        </button>
                        <button id="accountSettingsBtn" class="menu-item">
                            <i class="fas fa-cog"></i>
                            Account Settings
                        </button>
                        <button id="logoutBtn" class="menu-item">
                            <i class="fas fa-sign-out-alt"></i>
                            Sign Out
                        </button>
                    </div>
                </div>
                <h1>Aviator Predictor</h1>
                <div class="header-actions">
                    <div class="user-display">
                        <span id="userEmail">user@example.com</span>
                    </div>
                </div>
            </div>
            
            <!-- Live Transaction Ticker -->
            <div class="transaction-ticker">
                <div class="ticker-content" id="tickerContent">
                    <!-- Transaction messages will be added here dynamically -->
                </div>
            </div>
            
            <!-- Notification Container -->
            <div id="notificationContainer" class="notification-container"></div>
            
            <div class="dashboard-content">
                <div class="predictor-container">
                    <div class="predictor-header">
                        <h2>Predictor</h2>
                        <span class="version">v12.0.5</span>
                    </div>
                    
                    <div class="graph-container">
                        <video id="graphVideo" autoplay loop muted playsinline class="graph-video">
                            <source src="videos/graph-video.mp4" type="video/mp4">
                            Your browser does not support video tag.
                        </video>
                        <div class="video-overlay"></div>
                        <div class="multiplier-display">1.00x</div>
                    </div>
                    
                    <div class="time-display">
                        <span id="currentTime">00:00:00</span>
                    </div>
                    
                    <div class="predict-button-container">
                        <button id="predictBtn" class="btn-predict">
                            <i class="fas fa-chart-line"></i>
                            Predict
                        </button>
                    </div>
                    
                    <div class="current-time" id="currentDate">
                        Loading...
                    </div>
                </div>
                
                <div class="strategy-info">
                    <h3>Winning Strategy</h3>
                    <div class="strategy-item">
                        <h4>Primary Target</h4>
                        <p>1.5x - 2.0x Multiplier Range - Focus on achievable multipliers with 65% success probability for consistent base wins</p>
                    </div>
                    <div class="strategy-item">
                        <h4>Bankroll Allocation</h4>
                        <p>2-3% Per Round - Conservative staking ensures extended gameplay sessions and bankroll preservation</p>
                    </div>
                    <div class="strategy-item">
                        <h4>Auto Cash-Out Setting</h4>
                        <p>2.00x Fixed - Eliminates emotional decision-making while securing steady 100% profit margins</p>
                    </div>
                    <div class="strategy-item">
                        <h4>Session Management</h4>
                        <p>Maximum 50 Rounds - Structured gameplay prevents fatigue-induced poor decision making</p>
                    </div>
                    <div class="strategy-item">
                        <h4>Stop-Loss Protocol</h4>
                        <p>20% Daily Bankroll - Strict loss limits maintained through disciplined adherence</p>
                    </div>
                    <div class="strategy-item">
                        <h4>Expected Performance Outcomes</h4>
                        <p>Steady, sustainable gameplay achieving approximately 45-50% win rate with consistent profit accumulation. Perfect methodology for learning comprehensive Aviator mechanics while maintaining entertainment value and complete bankroll management.</p>
                    </div>
                </div>
                
                <div class="deposit-container">
                    <h2>Payment Options</h2>
                    <div class="deposit-options">
                        <div class="deposit-item" data-amount="50" data-duration="2">
                            <div class="deposit-info">
                                <h3>Deposit 50</h3>
                                <p>Predict for 2 minutes</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="100" data-duration="5">
                            <div class="deposit-info">
                                <h3>Deposit 100</h3>
                                <p>Predict for 5 minutes</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="250" data-duration="15">
                            <div class="deposit-info">
                                <h3>Deposit 250</h3>
                                <p>Predict for 15 minutes</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="700" data-duration="37">
                            <div class="deposit-info">
                                <h3>Deposit 700</h3>
                                <p>Predict for 37 minutes</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="1500" data-duration="70">
                            <div class="deposit-info">
                                <h3>Deposit 1500</h3>
                                <p>Predict for 70 minutes</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="5000" data-duration="300">
                            <div class="deposit-info">
                                <h3>Deposit 5000</h3>
                                <p>Predict for 5 hours</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                        <div class="deposit-item" data-amount="10000" data-duration="43200">
                            <div class="deposit-info">
                                <h3>Deposit 10000</h3>
                                <p>Predict for 12 hours</p>
                            </div>
                            <button class="btn-deposit">
                                <i class="fas fa-arrow-right"></i>
                            </button>
                        </div>
                    </div>
                </div>
                
                <div class="live-payments-container">
                    <h2>Live Payments</h2>
                    <div class="live-payments-list" id="livePaymentsList">
                        <!-- Live payments will be added here dynamically -->
                    </div>
                </div>
                
                <div class="stats-container">
                    <div class="stat-item">
                        <div class="stat-value" id="activePlayers">900</div>
                        <div class="stat-label">Active Players</div>
                    </div>
                    <div class="stat-item">
                        <div class="stat-value" id="roundsToday">8,294</div>
                        <div class="stat-label">Rounds Today</div>
                    </div>
                    <div class="stat-item">
                        <div class="stat-value" id="verifiedRTP">97.00%</div>
                        <div class="stat-label">Verified RTP</div>
                    </div>
                    <div class="stat-item">
                        <div class="stat-value" id="highestMultiplier">9,247x</div>
                        <div class="stat-label">Highest Multiplier</div>
                    </div>
                    <div class="stat-item">
                        <div class="stat-value" id="averageCrash">2.58x</div>
                        <div class="stat-label">Average Crash</div>
                    </div>
                    <div class="stat-item">
                        <div class="stat-value" id="todayPlus">73100x+</div>
                        <div class="stat-label">Today</div>
                    </div>
                </div>
                
                <div class="footer-info">
                    <div class="betting-links">
                        <h3>Play Aviator on These Platforms</h3>
                        <div class="links-container">
                            <a href="https://betgr8.or.ke/aviator/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Betgr8</span>
                            </a>
                            <a href="https://betlion.ke/aviator" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Betlion</span>
                            </a>
                            <a href="https://aviator-bet.co.ke/betika" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Aviator Bet</span>
                            </a>
                            <a href="https://betikaviator.com/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Betik Aviator</span>
                            </a>
                            <a href="https://aviatorbetke.com/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Aviator Game</span>
                            </a>
                            <a href="https://bantubetaviator.or.ke/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Bantu Bet Aviator</span>
                            </a>
                            <a href="https://bangbet.com/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Bangbet</span>
                            </a>
                            <a href="https://bongobongo.com/" target="_blank" class="betting-link">
                                <i class="fas fa-external-link-alt"></i>
                                <span>Bongobongo</span>
                            </a>
                        </div>
                    </div>
                    <div class="win-info">
                        <p><i class="fas fa-trophy"></i> Win Big with Our Predictor</p>
                    </div>
                    <div class="copyright">
                        <p>©2025 PREDICT MORE</p>
                    </div>
                </div>
            </div>
        </div>
        
        <!-- Account Settings Modal -->
        <div id="accountSettingsModal" class="modal">
            <div class="modal-content">
                <div class="modal-header">
                    <h2>Account Settings</h2>
                    <button id="closeSettingsBtn" class="btn-close">
                        <i class="fas fa-times"></i>
                    </button>
                </div>
                <div class="settings-content">
                    <div class="settings-item">
                        <h3>Email Address</h3>
                        <p id="settingsEmail">user@example.com</p>
                    </div>
                    <div class="settings-item">
                        <h3>Total Prediction Amount Won</h3>
                        <p class="prediction-amount">0.00 KSH</p>
                    </div>
                    <div class="settings-item">
                        <button id="depositNowBtn" class="deposit-now-btn">
                            Deposit To Start Prediction Now
                        </button>
                    </div>
                </div>
            </div>
        </div>
        
        <!-- Payment Modal -->
        <div id="paymentModal" class="modal">
            <div class="modal-content">
                <div class="modal-header">
                    <h2>Complete Payment</h2>
                    <button id="closePaymentBtn" class="btn-close">
                        <i class="fas fa-times"></i>
                    </button>
                </div>
                <div class="payment-details">
                    <p>Amount: <span id="paymentAmount">50 KSH</span></p>
                    <p>Duration: <span id="paymentDuration">2 minutes</span></p>
                </div>
                <form id="paymentForm" class="payment-form">
                    <div class="input-group">
                        <div class="phone-prefix">+254</div>
                        <input type="tel" id="phoneNumber" placeholder="Enter phone number starting with 7..." required>
                        <span class="input-border"></span>
                        <div class="phone-error" id="phoneError">Please enter your number starting with 7, not 07</div>
                    </div>
                    <button type="submit" class="btn-primary">
                        <i class="fas fa-paper-plane"></i>
                        Deposit and Predict
                    </button>
                </form>
            </div>
        </div>
        
        <!-- Processing Payment Modal -->
        <div id="processingModal" class="modal">
            <div class="modal-content processing-content">
                <div class="processing-animation">
                    <div class="spinner"></div>
                </div>
                <h2>Processing Payment</h2>
                <p>Please confirm via M-Pesa STK message sent to your phone.</p>
                <p>This may take a few seconds...</p>
                <div class="processing-timer">
                    <span id="processingTimer">30</span>
                </div>
            </div>
        </div>
    </div>
    
    <script src="js/main.js"></script>
</body>
</html>
EOF
echo "✅ public/index.html created."

# 7. Create public CSS file with modern mobile-friendly design
echo "📄 Creating public CSS file with modern mobile-friendly design..."
cat > public/css/style.css << 'EOF'
/* --- Global Styles & Variables --- */
:root {
    --bg-primary: #000000;
    --bg-secondary: #0a0a0a;
    --bg-card: rgba(10, 10, 10, 0.95);
    --accent-red: #e94560;
    --accent-red-dark: #b73750;
    --accent-red-light: #ff6b6b;
    --accent-gold: #ffd700;
    --text-primary: #ffffff;
    --text-secondary: #b0b0b0;
    --border-color: rgba(233, 69, 96, 0.3);
    --shadow-color: rgba(0, 0, 0, 0.5);
    --gradient-primary: linear-gradient(135deg, var(--accent-red), var(--accent-red-dark));
    --gradient-secondary: linear-gradient(135deg, #667eea, #764ba2);
    --success-green: #4caf50;
    --success-green-dark: #2e7d32;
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
    min-height: 100vh;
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

/* --- Notification Styles --- */
.notification-container {
    position: fixed;
    top: 20px;
    right: 20px;
    z-index: 2000;
    display: flex;
    flex-direction: column;
    gap: 10px;
}

.notification {
    background: var(--success-green);
    color: white;
    padding: 10px 15px;
    border-radius: 8px;
    box-shadow: 0 4px 12px rgba(0, 0, 0, 0.3);
    animation: slideInRight 0.5s ease, fadeOut 0.5s ease 4.5s forwards;
    display: flex;
    align-items: center;
    gap: 8px;
    min-width: 200px;
    font-weight: 600;
    font-size: 0.9rem;
}

@keyframes slideInRight {
    from {
        transform: translateX(100%);
        opacity: 0;
    }
    to {
        transform: translateX(0);
        opacity: 1;
    }
}

@keyframes fadeOut {
    from {
        opacity: 1;
    }
    to {
        opacity: 0;
    }
}

/* --- Auth Screen (Login/Signup) --- */
.auth-container {
    position: relative;
    display: flex;
    flex-direction: column;
    justify-content: center;
    align-items: center;
    min-height: 100vh;
    padding: 1rem;
    background: var(--bg-primary);
    overflow: hidden;
}

.auth-container::before {
    content: '';
    position: absolute;
    top: 0;
    left: 0;
    right: 0;
    bottom: 0;
    background: 
        radial-gradient(circle at 20% 50%, rgba(233, 69, 96, 0.1) 0%, transparent 50%),
        radial-gradient(circle at 80% 80%, rgba(102, 126, 234, 0.1) 0%, transparent 50%),
        radial-gradient(circle at 40% 20%, rgba(255, 215, 0, 0.05) 0%, transparent 50%);
    pointer-events: none;
}

.auth-content {
    position: relative;
    z-index: 2;
    width: 100%;
    max-width: 420px;
    background: var(--bg-card);
    backdrop-filter: blur(20px);
    border-radius: 24px;
    padding: 2.5rem;
    box-shadow: 0 20px 40px var(--shadow-color);
    animation: slideUp 0.5s ease-out;
}

@keyframes slideUp {
    from {
        opacity: 0;
        transform: translateY(30px);
    }
    to {
        opacity: 1;
        transform: translateY(0);
    }
}

.logo {
    text-align: center;
    margin-bottom: 2.5rem;
}

.aviator-logo {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 1rem;
    margin-bottom: 1rem;
}

.airplane-logo {
    width: 80px;
    height: 80px;
    border-radius: 50%;
    overflow: hidden;
    border: 3px solid var(--accent-red);
    cursor: pointer;
    transition: all 0.3s ease;
}

.airplane-logo:hover {
    transform: scale(1.05);
    box-shadow: 0 8px 20px rgba(233, 69, 96, 0.3);
}

.logo-image {
    width: 100%;
    height: 100%;
    object-fit: cover;
}

.logo-text h1 {
    font-size: 2.5rem;
    font-weight: 800;
    background: var(--gradient-primary);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
    background-clip: text;
    letter-spacing: -1px;
}

.logo-text span {
    font-size: 1.2rem;
    color: var(--text-secondary);
    font-weight: 600;
    letter-spacing: 2px;
    text-transform: uppercase;
}

.version {
    color: var(--accent-red);
    font-size: 0.9rem;
    font-weight: 600;
    opacity: 0.8;
}

.auth-tabs {
    display: flex;
    margin-bottom: 2rem;
    background: var(--bg-secondary);
    border-radius: 16px;
    padding: 0.25rem;
    position: relative;
}

.tab-btn {
    flex: 1;
    padding: 1rem;
    background: transparent;
    border: none;
    color: var(--text-secondary);
    font-size: 0.95rem;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.3s ease;
    border-radius: 12px;
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.5rem;
    position: relative;
    z-index: 2;
}

.tab-btn i {
    font-size: 0.9rem;
}

.tab-btn.active {
    color: var(--text-primary);
    background: var(--gradient-primary);
    box-shadow: 0 4px 12px rgba(233, 69, 96, 0.3);
}

.auth-form {
    display: none;
}
.auth-form.active { display: block; }

.input-group {
    position: relative;
    margin-bottom: 1.8rem;
}

.input-icon {
    position: absolute;
    left: 1.2rem;
    top: 50%;
    transform: translateY(-50%);
    color: var(--text-secondary);
    font-size: 1.1rem;
    transition: color 0.3s ease;
    z-index: 1;
}

input {
    width: 100%;
    padding: 1.2rem 1.2rem 1.2rem 3.5rem;
    border: 2px solid transparent;
    border-radius: 16px;
    background: var(--bg-secondary);
    color: var(--text-primary);
    font-size: 1rem;
    transition: all 0.3s ease;
    position: relative;
}

input::placeholder { 
    color: var(--text-secondary);
    opacity: 0.7;
}

input:focus {
    outline: none;
    border-color: var(--accent-red);
    background: rgba(233, 69, 96, 0.05);
}

input:focus + .input-border {
    transform: scaleX(1);
}

.input-border {
    position: absolute;
    bottom: 0;
    left: 0;
    width: 100%;
    height: 2px;
    background: var(--gradient-primary);
    transform: scaleX(0);
    transition: transform 0.3s ease;
}

.btn-auth {
    width: 100%;
    padding: 1.3rem;
    border: none;
    border-radius: 16px;
    background: var(--gradient-primary);
    color: var(--text-primary);
    font-size: 1.1rem;
    font-weight: 700;
    cursor: pointer;
    transition: all 0.3s ease;
    text-transform: uppercase;
    letter-spacing: 1px;
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.5rem;
    position: relative;
    overflow: hidden;
}

.btn-auth::before {
    content: '';
    position: absolute;
    top: 0;
    left: -100%;
    width: 100%;
    height: 100%;
    background: linear-gradient(90deg, transparent, rgba(255, 255, 255, 0.2), transparent);
    transition: left 0.5s ease;
}

.btn-auth:hover::before {
    left: 100%;
}

.btn-auth:hover {
    transform: translateY(-2px);
    box-shadow: 0 10px 25px rgba(233, 69, 96, 0.4);
}

.btn-auth:active {
    transform: translateY(0);
}

.btn-auth i {
    transition: transform 0.3s ease;
}

.btn-auth:hover i {
    transform: translateX(5px);
}

.auth-message {
    margin-top: 1.5rem;
    padding: 1rem;
    border-radius: 12px;
    text-align: center;
    font-size: 0.9rem;
    display: none;
    animation: slideDown 0.3s ease;
}

@keyframes slideDown {
    from {
        opacity: 0;
        transform: translateY(-10px);
    }
    to {
        opacity: 1;
        transform: translateY(0);
    }
}

.auth-message.error {
    background: rgba(233, 69, 96, 0.1);
    color: var(--accent-red);
    border: 1px solid rgba(233, 69, 96, 0.3);
}

.auth-message.success {
    background: rgba(76, 175, 80, 0.1);
    color: var(--success-green);
    border: 1px solid rgba(76, 175, 80, 0.3);
}

/* --- Dashboard Screen --- */
.dashboard-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 1rem 1.5rem;
    background-color: var(--bg-secondary);
    position: relative;
}

.menu-button-container {
    position: relative;
}

.menu-button {
    width: 45px;
    height: 45px;
    border-radius: 50%;
    border: none;
    background: var(--gradient-primary);
    color: var(--text-primary);
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    transition: all 0.3s ease;
    font-size: 1.2rem;
}

.menu-button:hover {
    transform: scale(1.1);
    box-shadow: 0 5px 15px rgba(233, 69, 96, 0.4);
}

.menu-dropdown {
    position: absolute;
    top: 55px;
    left: 0;
    background: var(--bg-card);
    border-radius: 12px;
    box-shadow: 0 10px 30px var(--shadow-color);
    min-width: 200px;
    z-index: 100;
    display: none;
    overflow: hidden;
}

.menu-dropdown.active {
    display: block;
    animation: slideDown 0.3s ease;
}

.menu-item {
    width: 100%;
    padding: 1rem 1.2rem;
    background: transparent;
    border: none;
    color: var(--text-primary);
    font-size: 0.95rem;
    text-align: left;
    cursor: pointer;
    transition: all 0.3s ease;
    display: flex;
    align-items: center;
    gap: 0.8rem;
}

.menu-item:hover {
    background: rgba(233, 69, 96, 0.1);
}

.menu-item i {
    color: var(--accent-red);
    width: 20px;
    text-align: center;
}

.dashboard-header h1 {
    font-size: 1.8rem;
    background: var(--gradient-primary);
    -webkit-background-clip: text;
    -webkit-text-fill-color: transparent;
    background-clip: text;
}

.header-actions {
    display: flex;
    align-items: center;
    gap: 1rem;
}

.user-display {
    padding: 0.5rem 1rem;
    background: rgba(233, 69, 96, 0.1);
    border-radius: 20px;
    font-size: 0.9rem;
    color: var(--text-primary);
}

.btn-icon {
    width: 45px;
    height: 45px;
    border-radius: 50%;
    border: none;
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
    transform: scale(1.1);
}

/* Transaction Ticker */
.transaction-ticker {
    background: var(--bg-secondary);
    padding: 0.8rem 0;
    overflow: hidden;
    position: relative;
    height: 40px;
}

.ticker-content {
    display: flex;
    position: absolute;
    white-space: nowrap;
    animation: ticker 30s linear infinite;
}

.ticker-item {
    color: var(--success-green);
    padding: 0 2rem;
    font-size: 0.9rem;
    font-weight: 600;
}

@keyframes ticker {
    0% { transform: translateX(100%); }
    100% { transform: translateX(-100%); }
}

.dashboard-content {
    padding: 1.5rem;
    display: flex;
    flex-direction: column;
    gap: 1.5rem;
    background: var(--bg-primary);
    min-height: calc(100vh - 73px);
}

.predictor-container, .deposit-container, .footer-info, .live-payments-container, .strategy-info, .stats-container {
    background: var(--bg-card);
    border-radius: 20px;
    padding: 1.5rem;
    box-shadow: 0 10px 30px var(--shadow-color);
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
    height: 0;
    padding-bottom: 56.25%; /* 16:9 aspect ratio */
    background: var(--bg-secondary);
    border-radius: 20px;
    overflow: hidden;
    margin-bottom: 1rem;
}

.graph-video {
    position: absolute;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    object-fit: cover;
}

.video-overlay {
    position: absolute;
    top: 0;
    left: 0;
    right: 0;
    bottom: 0;
    background: rgba(0, 0, 0, 0.1);
    pointer-events: none;
}

.multiplier-display {
    position: absolute;
    top: 20px;
    left: 20px;
    font-size: 2.5rem;
    font-weight: bold;
    color: var(--accent-red);
    text-shadow: 0 0 10px var(--accent-red);
    z-index: 1;
}

.time-display {
    display: flex;
    justify-content: center;
    margin-bottom: 1rem;
}

#currentTime {
    font-size: 1.2rem;
    font-weight: 600;
    color: var(--text-primary);
    background: var(--bg-secondary);
    padding: 0.5rem 1rem;
    border-radius: 12px;
}

.predict-button-container {
    display: flex;
    justify-content: center;
    margin-bottom: 1rem;
}

.btn-predict {
    width: 120px;
    height: 120px;
    border-radius: 50%;
    border: none;
    background: var(--gradient-primary);
    color: var(--text-primary);
    font-size: 1.2rem;
    font-weight: 700;
    cursor: pointer;
    transition: all 0.3s ease;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 0.5rem;
    box-shadow: 0 10px 30px rgba(233, 69, 96, 0.4);
    text-transform: uppercase;
    letter-spacing: 1px;
}

.btn-predict:hover {
    transform: scale(1.1);
    box-shadow: 0 15px 40px rgba(233, 69, 96, 0.5);
}

.btn-predict:active {
    transform: scale(0.95);
}

.btn-predict i {
    font-size: 2rem;
}

.current-time {
    text-align: center;
    color: var(--text-secondary);
    font-size: 0.9rem;
    margin-top: 0.5rem;
}

.strategy-info {
    margin-bottom: 1.5rem;
}

.strategy-info h3 {
    font-size: 1.5rem;
    color: var(--accent-red);
    margin-bottom: 1rem;
    text-align: center;
}

.strategy-item {
    margin-bottom: 1.5rem;
}

.strategy-item h4 {
    color: var(--text-primary);
    font-size: 1.1rem;
    margin-bottom: 0.5rem;
}

.strategy-item p {
    color: var(--text-secondary);
    font-size: 0.9rem;
    line-height: 1.5;
}

.deposit-container h2 {
    margin-bottom: 1.5rem;
    font-size: 1.5rem;
    color: var(--text-primary);
    text-align: center;
}

.deposit-options {
    display: flex;
    flex-direction: column;
    gap: 1rem;
}

.deposit-item {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 1.2rem;
    background: var(--bg-secondary);
    border-radius: 16px;
    transition: all 0.3s ease;
}

.deposit-item:hover {
    transform: translateX(5px);
}

.deposit-info h3 {
    color: var(--accent-red);
    font-size: 1.1rem;
    margin-bottom: 0.3rem;
}

.deposit-info p {
    color: var(--text-secondary);
    font-size: 0.9rem;
}

.btn-deposit {
    width: 50px;
    height: 50px;
    border-radius: 50%;
    border: none;
    background: var(--success-green);
    color: white;
    font-size: 1.2rem;
    cursor: pointer;
    transition: all 0.3s ease;
    display: flex;
    align-items: center;
    justify-content: center;
}

.btn-deposit:hover {
    transform: scale(1.1);
    box-shadow: 0 5px 15px rgba(76, 175, 80, 0.4);
}

.live-payments-container h2 {
    margin-bottom: 1.5rem;
    font-size: 1.5rem;
    color: var(--text-primary);
    text-align: center;
}

.live-payments-list {
    display: flex;
    flex-direction: column;
    gap: 0.8rem;
    max-height: 200px;
    overflow-y: auto;
}

.live-payment-item {
    display: flex;
    justify-content: space-between;
    align-items: center;
    padding: 0.8rem 1rem;
    background: var(--bg-secondary);
    border-radius: 12px;
    animation: fadeIn 0.5s ease;
}

.live-payment-item .phone { 
    color: var(--accent-red); 
    font-weight: 600; 
}

.live-payment-item .amount { 
    color: var(--success-green); 
    font-weight: 600; 
}

.stats-container {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
    gap: 1rem;
    margin-bottom: 1.5rem;
}

.stat-item {
    background: var(--bg-secondary);
    border-radius: 12px;
    padding: 1rem;
    text-align: center;
    transition: all 0.3s ease;
}

.stat-item:hover {
    transform: translateY(-5px);
    box-shadow: 0 10px 20px rgba(0, 0, 0, 0.2);
}

.stat-value {
    font-size: 1.8rem;
    font-weight: 700;
    color: var(--accent-red);
    margin-bottom: 0.5rem;
}

.stat-label {
    font-size: 0.9rem;
    color: var(--text-secondary);
}

.footer-info {
    display: flex;
    flex-direction: column;
    gap: 1.5rem;
}

.betting-links h3 {
    font-size: 1.3rem;
    color: var(--text-primary);
    margin-bottom: 1rem;
    text-align: center;
}

.links-container {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(150px, 1fr));
    gap: 1rem;
}

.betting-link {
    display: flex;
    align-items: center;
    gap: 0.5rem;
    padding: 0.8rem 1rem;
    background: var(--bg-secondary);
    border-radius: 12px;
    color: var(--text-primary);
    text-decoration: none;
    transition: all 0.3s ease;
    font-size: 0.9rem;
}

.betting-link:hover {
    background: var(--accent-red);
    transform: translateY(-3px);
    box-shadow: 0 5px 15px rgba(233, 69, 96, 0.3);
}

.win-info {
    text-align: center;
    padding: 1rem;
    background: var(--bg-secondary);
    border-radius: 12px;
}

.win-info p {
    font-size: 1.1rem;
    color: var(--accent-gold);
    font-weight: 600;
}

.win-info i {
    margin-right: 0.5rem;
}

.copyright {
    text-align: center;
    padding: 1rem;
    background: var(--bg-secondary);
    border-radius: 12px;
}

.copyright p {
    font-size: 0.9rem;
    color: var(--text-secondary);
}

/* --- Modals --- */
.modal {
    display: none;
    position: fixed;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    background: rgba(0, 0, 0, 0.8);
    z-index: 1000;
    align-items: center;
    justify-content: center;
}

.modal.active {
    display: flex;
}

.modal-content {
    background: var(--bg-card);
    border-radius: 20px;
    padding: 2rem;
    width: 90%;
    max-width: 500px;
    box-shadow: 0 20px 60px rgba(0, 0, 0, 0.5);
    animation: modalSlideIn 0.3s ease;
}

@keyframes modalSlideIn {
    from {
        opacity: 0;
        transform: translateY(-30px);
    }
    to {
        opacity: 1;
        transform: translateY(0);
    }
}

.modal-header {
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 1.5rem;
}

.modal-header h2 {
    font-size: 1.5rem;
    color: var(--text-primary);
}

.btn-close {
    width: 40px;
    height: 40px;
    border-radius: 50%;
    border: none;
    background: var(--bg-secondary);
    color: var(--text-secondary);
    display: flex;
    align-items: center;
    justify-content: center;
    cursor: pointer;
    transition: all 0.3s ease;
}

.btn-close:hover {
    background: var(--accent-red);
    color: var(--text-primary);
}

.payment-details {
    margin-bottom: 1.5rem;
}

.payment-details p {
    margin-bottom: 0.5rem;
    font-size: 1.1rem;
}

.payment-details span {
    color: var(--accent-red);
    font-weight: 600;
}

.payment-form .input-group {
    display: flex;
    align-items: center;
    background: var(--bg-secondary);
    border-radius: 12px;
    padding: 0.5rem;
    margin-bottom: 1.5rem;
    position: relative;
}

.phone-prefix {
    padding: 0 1rem;
    color: var(--text-secondary);
    font-weight: 600;
    border-right: 1px solid var(--border-color);
    margin-right: 0.5rem;
}

.payment-form input {
    flex: 1;
    padding: 0.8rem;
    border: none;
    background: transparent;
    color: var(--text-primary);
    font-size: 0.9rem;
}

.phone-error {
    position: absolute;
    bottom: -20px;
    left: 0;
    color: var(--accent-red);
    font-size: 0.8rem;
    display: none;
}

.phone-error.active {
    display: block;
}

.btn-primary {
    width: 100%;
    padding: 1rem;
    border: none;
    border-radius: 12px;
    background: var(--gradient-primary);
    color: var(--text-primary);
    font-size: 1.1rem;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.3s ease;
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.5rem;
}

.btn-primary:hover {
    transform: translateY(-2px);
    box-shadow: 0 10px 25px rgba(233, 69, 96, 0.4);
}

.processing-content {
    text-align: center;
    max-width: 400px;
}

.processing-animation {
    margin-bottom: 1.5rem;
}

.spinner {
    width: 60px;
    height: 60px;
    border: 4px solid var(--bg-secondary);
    border-top: 4px solid var(--accent-red);
    border-radius: 50%;
    animation: spin 1s linear infinite;
    margin: 0 auto;
}

@keyframes spin {
    0% { transform: rotate(0deg); }
    100% { transform: rotate(360deg); }
}

.processing-content h2 {
    font-size: 1.5rem;
    color: var(--text-primary);
    margin-bottom: 1rem;
}

.processing-content p {
    color: var(--text-secondary);
    margin-bottom: 0.5rem;
}

.processing-timer {
    margin-top: 1.5rem;
    font-size: 2rem;
    font-weight: 700;
    color: var(--accent-red);
}

.settings-content {
    display: flex;
    flex-direction: column;
    gap: 1.5rem;
}

.settings-item {
    padding: 1rem;
    background: var(--bg-secondary);
    border-radius: 12px;
}

.settings-item h3 {
    font-size: 1rem;
    color: var(--text-secondary);
    margin-bottom: 0.5rem;
}

.settings-item p {
    font-size: 1.1rem;
    color: var(--text-primary);
}

.prediction-amount {
    color: var(--success-green) !important;
    font-weight: 600;
}

.deposit-now-btn {
    width: 100%;
    padding: 1rem;
    border: none;
    border-radius: 12px;
    background: var(--gradient-primary);
    color: var(--text-primary);
    font-size: 1rem;
    font-weight: 600;
    cursor: pointer;
    transition: all 0.3s ease;
}

.deposit-now-btn:hover {
    transform: translateY(-2px);
    box-shadow: 0 10px 25px rgba(233, 69, 96, 0.4);
}

/* --- Responsive Design --- */
@media (max-width: 768px) {
    .auth-content {
        padding: 2rem 1.5rem;
    }
    
    .aviator-logo {
        flex-direction: column;
        gap: 0.5rem;
    }
    
    .logo-text h1 {
        font-size: 2rem;
    }
    
    .dashboard-header h1 {
        font-size: 1.4rem;
    }
    
    .stats-container {
        grid-template-columns: repeat(2, 1fr);
    }
    
    .links-container {
        grid-template-columns: repeat(2, 1fr);
    }
    
    .modal-content {
        padding: 1.5rem;
    }
    
    .notification-container {
        right: 10px;
        left: 10px;
    }
    
    .notification {
        min-width: auto;
        width: 100%;
    }
}

@media (max-width: 480px) {
    .auth-content {
        padding: 1.5rem 1rem;
    }
    
    .btn-predict {
        width: 100px;
        height: 100px;
        font-size: 1rem;
    }
    
    .btn-predict i {
        font-size: 1.5rem;
    }
    
    .stats-container {
        grid-template-columns: 1fr;
    }
    
    .links-container {
        grid-template-columns: 1fr;
    }
}
EOF
echo "✅ public/css/style.css created."

# 8. Create fixed JavaScript file with proper JWT handling and UI updates
echo "📄 Creating fixed JavaScript file with proper JWT handling and UI updates..."
cat > public/js/main.js << 'EOF'
// Global variables
let currentUser = null;
let authToken = null;
let stkPushTimer = null;

// DOM elements
const authScreen = document.getElementById('authScreen');
const dashboardScreen = document.getElementById('dashboardScreen');
const loginTab = document.getElementById('loginTab');
const signupTab = document.getElementById('signupTab');
const loginForm = document.getElementById('loginForm');
const signupForm = document.getElementById('signupForm');
const loginFormElement = document.getElementById('loginFormElement');
const signupFormElement = document.getElementById('signupFormElement');
const authMessage = document.getElementById('authMessage');
const userEmail = document.getElementById('userEmail');
const logoutBtn = document.getElementById('logoutBtn');
const menuButton = document.getElementById('menuButton');
const menuDropdown = document.getElementById('menuDropdown');
const paymentMenuBtn = document.getElementById('paymentMenuBtn');
const accountSettingsBtn = document.getElementById('accountSettingsBtn');
const paymentModal = document.getElementById('paymentModal');
const closePaymentBtn = document.getElementById('closePaymentBtn');
const paymentForm = document.getElementById('paymentForm');
const phoneNumber = document.getElementById('phoneNumber');
const phoneError = document.getElementById('phoneError');
const processingModal = document.getElementById('processingModal');
const processingTimer = document.getElementById('processingTimer');
const depositItems = document.querySelectorAll('.deposit-item');
const btnDeposit = document.querySelectorAll('.btn-deposit');
const paymentAmount = document.getElementById('paymentAmount');
const paymentDuration = document.getElementById('paymentDuration');
const livePaymentsList = document.getElementById('livePaymentsList');
const tickerContent = document.getElementById('tickerContent');
const predictBtn = document.getElementById('predictBtn');
const currentTime = document.getElementById('currentTime');
const currentDate = document.getElementById('currentDate');
const activePlayers = document.getElementById('activePlayers');
const roundsToday = document.getElementById('roundsToday');
const verifiedRTP = document.getElementById('verifiedRTP');
const highestMultiplier = document.getElementById('highestMultiplier');
const averageCrash = document.getElementById('averageCrash');
const todayPlus = document.getElementById('todayPlus');
const accountSettingsModal = document.getElementById('accountSettingsModal');
const closeSettingsBtn = document.getElementById('closeSettingsBtn');
const settingsEmail = document.getElementById('settingsEmail');
const depositNowBtn = document.getElementById('depositNowBtn');
const notificationContainer = document.getElementById('notificationContainer');

// Initialize app
document.addEventListener('DOMContentLoaded', () => {
    // Check if user is already logged in
    const savedToken = localStorage.getItem('authToken');
    const savedUser = localStorage.getItem('currentUser');
    
    if (savedToken && savedUser) {
        authToken = savedToken;
        currentUser = JSON.parse(savedUser);
        showDashboard();
    }
    
    // Set up event listeners
    setupEventListeners();
    
    // Update time displays
    updateTime();
    setInterval(updateTime, 1000);
    
    // Update stats
    updateStats();
    setInterval(updateStats, 30000);
    
    // Generate live payments
    generateLivePayments();
    setInterval(generateLivePayments, 5000);
    
    // Generate ticker content
    generateTickerContent();
    setInterval(generateTickerContent, 20000);
    
    // Generate win notifications
    generateWinNotifications();
    setInterval(generateWinNotifications, 15000);
});

// Set up event listeners
function setupEventListeners() {
    // Auth tabs
    loginTab.addEventListener('click', () => {
        loginTab.classList.add('active');
        signupTab.classList.remove('active');
        loginForm.classList.add('active');
        signupForm.classList.remove('active');
        hideAuthMessage();
    });
    
    signupTab.addEventListener('click', () => {
        signupTab.classList.add('active');
        loginTab.classList.remove('active');
        signupForm.classList.add('active');
        loginForm.classList.remove('active');
        hideAuthMessage();
    });
    
    // Auth forms
    loginFormElement.addEventListener('submit', handleLogin);
    signupFormElement.addEventListener('submit', handleSignup);
    
    // Menu
    menuButton.addEventListener('click', () => {
        menuDropdown.classList.toggle('active');
    });
    
    // Menu items
    paymentMenuBtn.addEventListener('click', () => {
        menuDropdown.classList.remove('active');
        // Scroll to payment options
        const depositContainer = document.querySelector('.deposit-container');
        if (depositContainer) {
            depositContainer.scrollIntoView({ behavior: 'smooth', block: 'center' });
            
            // Highlight payment options
            depositContainer.style.transition = 'all 0.3s ease';
            depositContainer.style.boxShadow = '0 0 30px rgba(233, 69, 96, 0.7)';
            
            setTimeout(() => {
                depositContainer.style.boxShadow = '0 10px 30px rgba(0, 0, 0, 0.5)';
            }, 2000);
        }
    });
    
    accountSettingsBtn.addEventListener('click', () => {
        menuDropdown.classList.remove('active');
        settingsEmail.textContent = currentUser.email;
        accountSettingsModal.classList.add('active');
    });
    
    logoutBtn.addEventListener('click', () => {
        logout();
    });
    
    // Modals
    closePaymentBtn.addEventListener('click', () => {
        paymentModal.classList.remove('active');
    });
    
    closeSettingsBtn.addEventListener('click', () => {
        accountSettingsModal.classList.remove('active');
    });
    
    depositNowBtn.addEventListener('click', () => {
        accountSettingsModal.classList.remove('active');
        // Scroll to payment options
        const depositContainer = document.querySelector('.deposit-container');
        if (depositContainer) {
            depositContainer.scrollIntoView({ behavior: 'smooth', block: 'center' });
            
            // Highlight payment options
            depositContainer.style.transition = 'all 0.3s ease';
            depositContainer.style.boxShadow = '0 0 30px rgba(233, 69, 96, 0.7)';
            
            setTimeout(() => {
                depositContainer.style.boxShadow = '0 10px 30px rgba(0, 0, 0, 0.5)';
            }, 2000);
        }
    });
    
    // Payment form
    paymentForm.addEventListener('submit', handlePayment);
    
    // Phone number validation
    phoneNumber.addEventListener('input', () => {
        const value = phoneNumber.value.trim();
        
        if (value.startsWith('07')) {
            phoneError.classList.add('active');
            phoneNumber.style.borderColor = 'var(--accent-red)';
        } else {
            phoneError.classList.remove('active');
            phoneNumber.style.borderColor = 'transparent';
        }
    });
    
    // Deposit buttons
    btnDeposit.forEach((button, index) => {
        button.addEventListener('click', () => {
            const depositItem = depositItems[index];
            const amount = depositItem.dataset.amount;
            const duration = depositItem.dataset.duration;
            openPaymentModal(amount, duration);
        });
    });
    
    // Predict button - redirect to payment options
    predictBtn.addEventListener('click', () => {
        // Scroll to payment options
        const depositContainer = document.querySelector('.deposit-container');
        if (depositContainer) {
            depositContainer.scrollIntoView({ behavior: 'smooth', block: 'center' });
            
            // Highlight payment options
            depositContainer.style.transition = 'all 0.3s ease';
            depositContainer.style.boxShadow = '0 0 30px rgba(233, 69, 96, 0.7)';
            
            setTimeout(() => {
                depositContainer.style.boxShadow = '0 10px 30px rgba(0, 0, 0, 0.5)';
            }, 2000);
        }
        
        // Show notification
        showNotification('Please make a deposit to start predicting', 'info');
    });
    
    // Close modals when clicking outside
    window.addEventListener('click', (e) => {
        if (e.target === paymentModal) {
            paymentModal.classList.remove('active');
        }
        if (e.target === accountSettingsModal) {
            accountSettingsModal.classList.remove('active');
        }
        if (e.target === processingModal) {
            processingModal.classList.remove('active');
            if (stkPushTimer) {
                clearInterval(stkPushTimer);
                stkPushTimer = null;
            }
        }
    });
}

// Handle login
async function handleLogin(e) {
    e.preventDefault();
    
    const email = document.getElementById('loginEmail').value;
    const password = document.getElementById('loginPassword').value;
    
    try {
        const response = await fetch('/api/login', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({ email, password })
        });
        
        const data = await response.json();
        
        if (data.success) {
            // Store user data and token
            currentUser = data.user;
            authToken = data.token;
            
            // Save to localStorage
            localStorage.setItem('authToken', authToken);
            localStorage.setItem('currentUser', JSON.stringify(currentUser));
            
            // Show dashboard
            showDashboard();
            showAuthMessage('Login successful!', 'success');
        } else {
            showAuthMessage(data.message, 'error');
        }
    } catch (error) {
        console.error('Login error:', error);
        showAuthMessage('An error occurred. Please try again.', 'error');
    }
}

// Handle signup
async function handleSignup(e) {
    e.preventDefault();
    
    const email = document.getElementById('signupEmail').value;
    const password = document.getElementById('signupPassword').value;
    const confirmPassword = document.getElementById('confirmPassword').value;
    
    if (password !== confirmPassword) {
        showAuthMessage('Passwords do not match!', 'error');
        return;
    }
    
    try {
        const response = await fetch('/api/register', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json'
            },
            body: JSON.stringify({ email, password })
        });
        
        const data = await response.json();
        
        if (data.success) {
            // Store user data and token
            currentUser = data.user;
            authToken = data.token;
            
            // Save to localStorage
            localStorage.setItem('authToken', authToken);
            localStorage.setItem('currentUser', JSON.stringify(currentUser));
            
            // Show dashboard
            showDashboard();
            showAuthMessage('Registration successful!', 'success');
        } else {
            showAuthMessage(data.message, 'error');
        }
    } catch (error) {
        console.error('Signup error:', error);
        showAuthMessage('An error occurred. Please try again.', 'error');
    }
}

// Handle payment
async function handlePayment(e) {
    e.preventDefault();
    
    const phone = phoneNumber.value.trim();
    
    // Validate phone number
    if (!phone || phone.length < 9) {
        showNotification('Please enter a valid phone number', 'error');
        return;
    }
    
    if (phone.startsWith('07')) {
        phoneError.classList.add('active');
        phoneNumber.style.borderColor = 'var(--accent-red)';
        showNotification('Please enter your number starting with 7, not 07', 'error');
        return;
    }
    
    // Get amount and duration from modal
    const amount = paymentAmount.textContent.replace(' KSH', '');
    const duration = paymentDuration.textContent;
    
    // Close payment modal
    paymentModal.classList.remove('active');
    
    // Show processing modal
    processingModal.classList.add('active');
    
    // Start countdown timer from 30 seconds
    let timeLeft = 30;
    processingTimer.textContent = timeLeft;
    
    stkPushTimer = setInterval(() => {
        timeLeft--;
        processingTimer.textContent = timeLeft;
        
        if (timeLeft <= 0) {
            clearInterval(stkPushTimer);
            stkPushTimer = null;
            processingModal.classList.remove('active');
            showNotification('Payment timed out. Please try again.', 'error');
        }
    }, 1000);
    
    try {
        // Send payment request with proper authorization header
        const response = await fetch('/api/stk-push', {
            method: 'POST',
            headers: {
                'Content-Type': 'application/json',
                'Authorization': `Bearer ${authToken}` // Fixed: Properly format the authorization header
            },
            body: JSON.stringify({ phoneNumber: phone, amount })
        });
        
        const data = await response.json();
        
        // Clear timer
        if (stkPushTimer) {
            clearInterval(stkPushTimer);
            stkPushTimer = null;
        }
        
        if (data.success) {
            // Add to live payments
            addLivePayment(phone, amount);
            
            // Close processing modal after a short delay
            setTimeout(() => {
                processingModal.classList.remove('active');
                showNotification(`Payment of KSH ${amount} initiated successfully!`, 'success');
            }, 2000);
            
            // Reset form
            paymentForm.reset();
        } else {
            processingModal.classList.remove('active');
            showNotification(data.message, 'error');
        }
    } catch (error) {
        console.error('Payment error:', error);
        if (stkPushTimer) {
            clearInterval(stkPushTimer);
            stkPushTimer = null;
        }
        processingModal.classList.remove('active');
        showNotification('Payment failed. Please try again.', 'error');
    }
}

// Show dashboard
function showDashboard() {
    authScreen.classList.remove('active');
    dashboardScreen.classList.add('active');
    userEmail.textContent = currentUser.email;
}

// Logout
function logout() {
    // Clear localStorage
    localStorage.removeItem('authToken');
    localStorage.removeItem('currentUser');
    
    // Clear global variables
    currentUser = null;
    authToken = null;
    
    // Show auth screen
    dashboardScreen.classList.remove('active');
    authScreen.classList.add('active');
    
    // Reset forms
    loginFormElement.reset();
    signupFormElement.reset();
    
    // Show message
    showAuthMessage('Logged out successfully', 'success');
}

// Open payment modal
function openPaymentModal(amount, duration) {
    paymentAmount.textContent = `${amount} KSH`;
    paymentDuration.textContent = duration.includes('hours') ? duration : `${duration} minutes`;
    paymentModal.classList.add('active');
}

// Show auth message
function showAuthMessage(message, type) {
    authMessage.textContent = message;
    authMessage.className = `auth-message ${type}`;
    authMessage.style.display = 'block';
    
    setTimeout(() => {
        hideAuthMessage();
    }, 5000);
}

// Hide auth message
function hideAuthMessage() {
    authMessage.style.display = 'none';
}

// Show notification
function showNotification(message, type = 'success') {
    const notification = document.createElement('div');
    notification.className = 'notification';
    
    if (type === 'error') {
        notification.style.background = 'var(--accent-red)';
    } else if (type === 'info') {
        notification.style.background = 'var(--accent-gold)';
    }
    
    notification.innerHTML = `
        <i class="fas fa-${type === 'success' ? 'check-circle' : type === 'error' ? 'exclamation-circle' : 'info-circle'}"></i>
        <span>${message}</span>
    `;
    
    notificationContainer.appendChild(notification);
    
    // Remove notification after 5 seconds
    setTimeout(() => {
        notification.remove();
    }, 5000);
}

// Generate win notifications
function generateWinNotifications() {
    // Generate random phone number with +254xxx prefix and random last 3 digits
    const randomSuffix = Math.floor(Math.random() * 900) + 100;
    const phoneNumber = `+254xxx${randomSuffix}`;
    
    // Generate random win amount
    const winAmounts = [250, 500, 750, 1000, 1500, 2000, 2500, 3000, 5000];
    const randomAmount = winAmounts[Math.floor(Math.random() * winAmounts.length)];
    
    // Show notification
    showNotification(`${phoneNumber} won KSH ${randomAmount}`, 'success');
}

// Update time
function updateTime() {
    const now = new Date();
    
    // Update current time
    const hours = String(now.getHours()).padStart(2, '0');
    const minutes = String(now.getMinutes()).padStart(2, '0');
    const seconds = String(now.getSeconds()).padStart(2, '0');
    currentTime.textContent = `${hours}:${minutes}:${seconds}`;
    
    // Update current date
    const options = { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' };
    currentDate.textContent = now.toLocaleDateString('en-US', options);
}

// Update stats
function updateStats() {
    // Simulate updating stats with random values
    activePlayers.textContent = (800 + Math.floor(Math.random() * 400)).toLocaleString();
    roundsToday.textContent = (8000 + Math.floor(Math.random() * 1000)).toLocaleString();
    verifiedRTP.textContent = (96 + Math.random() * 2).toFixed(2) + '%';
    
    const highest = Math.floor(Math.random() * 1000) + 9000;
    highestMultiplier.textContent = `${highest.toLocaleString()}x`;
    
    averageCrash.textContent = (2 + Math.random()).toFixed(2) + 'x';
    
    const today = Math.floor(Math.random() * 10000) + 70000;
    todayPlus.textContent = `${today.toLocaleString()}x+`;
}

// Generate live payments
function generateLivePayments() {
    const phoneNumbers = [
        '712345678', '723456789', '734567890', '745678901', '756789012',
        '767890123', '778901234', '789012345', '790123456', '701234567'
    ];
    
    const amounts = [50, 100, 250, 700, 1500, 5000, 10000];
    
    // Add new payment
    const phone = phoneNumbers[Math.floor(Math.random() * phoneNumbers.length)];
    const amount = amounts[Math.floor(Math.random() * amounts.length)];
    
    addLivePayment(phone, amount);
    
    // Keep only last 5 payments
    const payments = livePaymentsList.querySelectorAll('.live-payment-item');
    if (payments.length > 5) {
        payments[0].remove();
    }
}

// Add live payment to list
function addLivePayment(phone, amount) {
    // Generate random last 3 digits for phone number
    const randomSuffix = Math.floor(Math.random() * 900) + 100;
    const formattedPhone = `+254xxx${randomSuffix}`;
    
    const paymentItem = document.createElement('div');
    paymentItem.className = 'live-payment-item';
    paymentItem.innerHTML = `
        <span class="phone">${formattedPhone}</span>
        <span class="amount">${amount} KSH</span>
    `;
    
    livePaymentsList.insertBefore(paymentItem, livePaymentsList.firstChild);
}

// Generate ticker content
function generateTickerContent() {
    const messages = [
        'John K. won 2,500 KSH!',
        'Mary M. cashed out at 3.5x!',
        'David O. won 1,200 KSH!',
        'Sarah N. hit 5.2x multiplier!',
        'Peter K. won 800 KSH!',
        'Grace M. cashed out at 2.8x!',
        'James O. won 3,000 KSH!',
        'Lucy N. hit 4.1x multiplier!'
    ];
    
    tickerContent.innerHTML = '';
    
    // Add multiple messages for continuous scrolling
    for (let i = 0; i < 10; i++) {
        const message = messages[Math.floor(Math.random() * messages.length)];
        const tickerItem = document.createElement('span');
        tickerItem.className = 'ticker-item';
        tickerItem.textContent = message;
        tickerContent.appendChild(tickerItem);
    }
}
EOF
echo "✅ public/js/main.js created."

echo ""
echo "🎉 Setup completed successfully!"
echo ""
echo "📝 Next steps:"
echo "1. Run 'npm install' to install dependencies"
echo "2. Create a PostgreSQL database and update .env file"
echo "3. Run 'npm start' to start the application"
echo ""
echo "🔧 Updated features:"
echo "- Fixed JWT token authentication"
echo "- Added Sign Out option in menu"
echo "- Removed Supported Websites button from menu"
echo "- Predict button now redirects to payment options"
echo "- Account Settings 'Deposit and Predict' button redirects to payment options"
echo "- Notifications now show '+254xxxXXX won KSH XXX' format (smaller size)"
echo "- Removed 'and crashed out at' from notifications"
echo "- STK Push timer counts down from 30 seconds"
echo "- Phone number validation shows error for numbers starting with 07"
echo "- Payment button in menu redirects to payment options"
echo "- Live transaction numbers now show as '+254xxxXXX' format"
echo "- Added Bangbet and Bongobongo to supported websites"
echo "- Added copyright footer '©2025 PREDICT MORE'"
echo "- Improved error handling for authentication"
echo ""
echo "🚀 Your Aviator Predictor App is ready!"
