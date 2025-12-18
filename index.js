const express = require('express');
const cors = require('cors');
const dotenv = require('dotenv');
const { Pool } = require('pg');
const axios = require('axios');
const path = require('path');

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
    const newUser = await pool.query(
      'INSERT INTO users (email, password) VALUES ($1, $2) RETURNING id, email',
      [email, password]
    );
    res.status(201).json({ success: true, message: 'User registered successfully', user: newUser.rows[0] });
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
    if (user.rows.length === 0 || user.rows[0].password !== password) {
      return res.status(401).json({ success: false, message: 'Invalid credentials' });
    }
    res.status(200).json({ success: true, message: 'Login successful', user: { id: user.rows[0].id, email: user.rows[0].email } });
  } catch (error) {
    console.error('Login Error:', error);
    res.status(500).json({ success: false, message: 'Server error during login' });
  }
});

// Lipana STK Push
app.post('/api/stk-push', async (req, res) => {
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
