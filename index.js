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
const PORT = process.env.PORT || 3001; // Use 3001 as in your .env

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

// Database connection with proper Neon configuration
const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: {
        rejectUnauthorized: false,
        require: true
    },
    connectionTimeoutMillis: 5000,
    idleTimeoutMillis: 30000
});

// Test database connection
const testDatabaseConnection = async () => {
    let client;
    try {
        client = await pool.connect();
        logger('info', 'Database connected successfully');
        
        // Check if users table exists, create if not
        const checkTable = await client.query(`
            SELECT EXISTS (
                SELECT FROM information_schema.tables 
                WHERE table_name = 'users'
            );
        `);
        
        if (!checkTable.rows[0].exists) {
            logger('info', 'Creating users table...');
            await client.query(`
                CREATE TABLE users (
                    id SERIAL PRIMARY KEY,
                    email VARCHAR(255) UNIQUE NOT NULL,
                    password VARCHAR(255) NOT NULL,
                    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
                );
            `);
            logger('info', 'Users table created successfully');
        }
        
    } catch (error) {
        logger('error', 'Database connection failed', { 
            error: error.message,
            code: error.code,
            detail: error.detail
        });
        throw error;
    } finally {
        if (client) client.release();
    }
};

// Initialize database
testDatabaseConnection().catch(err => {
    logger('error', 'Failed to initialize database', err);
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

// Health check endpoint
app.get('/api/health', async (req, res) => {
    try {
        await pool.query('SELECT 1');
        res.json({ 
            success: true, 
            message: 'Server is running',
            database: 'connected',
            timestamp: new Date().toISOString()
        });
    } catch (error) {
        res.status(500).json({ 
            success: false, 
            message: 'Database connection error',
            error: error.message 
        });
    }
});

// --- API Routes ---

// User Registration
app.post('/api/register', async (req, res) => {
    const { email, password } = req.body;
    logger('info', 'Registration attempt', { email });
    
    if (!email || !password) {
        logger('warn', 'Registration missing fields', { email: !!email, password: !!password });
        return res.status(400).json({ success: false, message: 'Email and password are required' });
    }
    
    // Email validation
    const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
    if (!emailRegex.test(email)) {
        return res.status(400).json({ success: false, message: 'Invalid email format' });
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
            'INSERT INTO users (email, password) VALUES ($1, $2) RETURNING id, email, created_at',
            [email, hashedPassword]
        );
        
        // Create JWT token
        const token = jwt.sign({ 
            id: newUser.rows[0].id, 
            email: newUser.rows[0].email 
        }, process.env.JWT_SECRET, { expiresIn: '24h' });
        
        logger('info', 'Registration successful', { 
            userId: newUser.rows[0].id, 
            email: newUser.rows[0].email 
        });
        
        res.status(201).json({ 
            success: true, 
            message: 'User registered successfully', 
            user: { 
                id: newUser.rows[0].id, 
                email: newUser.rows[0].email,
                createdAt: newUser.rows[0].created_at
            },
            token
        });
    } catch (error) {
        logger('error', 'Registration error', { 
            error: error.message, 
            stack: error.stack 
        });
        res.status(500).json({ 
            success: false, 
            message: 'Server error during registration' 
        });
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
        const token = jwt.sign({ 
            id: user.rows[0].id, 
            email: user.rows[0].email 
        }, process.env.JWT_SECRET, { expiresIn: '24h' });
        
        logger('info', 'Login successful', { 
            userId: user.rows[0].id, 
            email: user.rows[0].email 
        });
        
        res.status(200).json({ 
            success: true, 
            message: 'Login successful', 
            user: { 
                id: user.rows[0].id, 
                email: user.rows[0].email 
            },
            token
        });
    } catch (error) {
        logger('error', 'Login error', { 
            error: error.message, 
            stack: error.stack 
        });
        res.status(500).json({ 
            success: false, 
            message: 'Server error during login' 
        });
    }
});

// Paystack Payment
app.post('/api/paystack-pay', authenticateToken, async (req, res) => {
    const { amount } = req.body;

    logger('info', 'Paystack payment attempt', {
        userId: req.user.id,
        amount
    });

    if (!amount || amount <= 0) {
        logger('warn', 'Invalid payment amount', { amount });
        return res.status(400).json({
            success: false,
            message: 'Valid amount is required'
        });
    }

    if (!process.env.PAYSTACK_SECRET_KEY) {
        logger('error', 'Missing Paystack secret key');
        return res.status(500).json({
            success: false,
            message: 'Payment configuration missing'
        });
    }

    try {
        const response = await axios.post(
            'https://api.paystack.co/transaction/initialize',
            {
                email: req.user.email,
                amount: amount * 100, // Paystack uses kobo
                currency: 'KES',
                callback_url: `http://localhost:${PORT}/api/payment-callback`,
                metadata: {
                    userId: req.user.id,
                    custom_fields: [
                        {
                            display_name: "User ID",
                            variable_name: "user_id",
                            value: req.user.id
                        }
                    ]
                }
            },
            {
                headers: {
                    Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`,
                    'Content-Type': 'application/json'
                },
                timeout: 10000
            }
        );

        logger('info', 'Paystack initialized successfully', {
            reference: response.data.data.reference
        });

        return res.status(200).json({
            success: true,
            authorization_url: response.data.data.authorization_url,
            reference: response.data.data.reference,
            access_code: response.data.data.access_code
        });

    } catch (error) {
        logger('error', 'Paystack error', {
            message: error.message,
            response: error.response?.data,
            status: error.response?.status
        });

        const errorMessage = error.response?.data?.message || 'Failed to initialize payment';
        
        return res.status(500).json({
            success: false,
            message: errorMessage
        });
    }
});

// Payment callback endpoint
app.get('/api/payment-callback', async (req, res) => {
    const { reference, trxref } = req.query;
    
    logger('info', 'Payment callback received', { reference, trxref });
    
    try {
        // Verify payment with Paystack
        const response = await axios.get(
            `https://api.paystack.co/transaction/verify/${reference || trxref}`,
            {
                headers: {
                    Authorization: `Bearer ${process.env.PAYSTACK_SECRET_KEY}`
                }
            }
        );
        
        if (response.data.data.status === 'success') {
            // Payment successful
            logger('info', 'Payment verified successfully', {
                reference: response.data.data.reference,
                amount: response.data.data.amount,
                email: response.data.data.customer.email
            });
            
            res.send(`
                <html>
                    <head>
                        <title>Payment Successful</title>
                        <style>
                            body {
                                font-family: Arial, sans-serif;
                                text-align: center;
                                padding: 50px;
                                background: linear-gradient(135deg, #667eea 0%, #764ba2 100%);
                                color: white;
                            }
                            .success-box {
                                background: rgba(255,255,255,0.1);
                                padding: 30px;
                                border-radius: 10px;
                                backdrop-filter: blur(10px);
                                display: inline-block;
                            }
                        </style>
                    </head>
                    <body>
                        <div class="success-box">
                            <h1>✅ Payment Successful!</h1>
                            <p>Your payment has been processed successfully.</p>
                            <p>You can now close this window and return to the app.</p>
                        </div>
                    </body>
                </html>
            `);
        } else {
            res.send('Payment not successful');
        }
    } catch (error) {
        logger('error', 'Payment verification failed', error);
        res.status(500).send('Payment verification failed');
    }
});

// User profile endpoint
app.get('/api/profile', authenticateToken, async (req, res) => {
    try {
        const user = await pool.query(
            'SELECT id, email, created_at FROM users WHERE id = $1',
            [req.user.id]
        );
        
        if (user.rows.length === 0) {
            return res.status(404).json({
                success: false,
                message: 'User not found'
            });
        }
        
        res.json({
            success: true,
            user: user.rows[0]
        });
    } catch (error) {
        logger('error', 'Profile fetch error', error);
        res.status(500).json({
            success: false,
            message: 'Server error'
        });
    }
});

// Serve the main HTML file for any other route
app.get('*', (req, res) => {
    logger('debug', 'Serving index.html', { path: req.path });
    res.sendFile(path.join(__dirname, 'public', 'index.html'));
});

// Error handling middleware
app.use((err, req, res, next) => {
    logger('error', 'Unhandled error', {
        error: err.message,
        stack: err.stack
    });
    
    res.status(500).json({
        success: false,
        message: 'Internal server error'
    });
});

// Start server
const server = app.listen(PORT, () => {
    logger('info', 'Server started successfully', { 
        port: PORT, 
        environment: process.env.NODE_ENV || 'development',
        node_version: process.version
    });
    console.log(`🚀 Server is running on http://localhost:${PORT}`);
});

// Graceful shutdown
process.on('SIGTERM', () => {
    logger('info', 'SIGTERM received, shutting down gracefully');
    server.close(() => {
        pool.end();
        logger('info', 'Server closed');
        process.exit(0);
    });
});

process.on('SIGINT', () => {
    logger('info', 'SIGINT received, shutting down gracefully');
    server.close(() => {
        pool.end();
        logger('info', 'Server closed');
        process.exit(0);
    });
});