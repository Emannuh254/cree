-- Create a database (run this command in your PostgreSQL terminal)
-- CREATE DATABASE aviator_db;

-- Connect to the new database
-- \c aviator_db

-- Create the users table
CREATE TABLE IF NOT EXISTS users (
    id SERIAL PRIMARY KEY,
    email VARCHAR(255) UNIQUE NOT NULL,
    password VARCHAR(255) NOT NULL, -- WARNING: Store hashed passwords in production
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);
