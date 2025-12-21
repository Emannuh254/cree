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

// Database connection with error handling - FIXED with explicit SSL
const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: {
        rejectUnauthorized: false // Required for Neon
    }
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