document.addEventListener('DOMContentLoaded', function() {
    // Logger function for debugging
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
        
        // Store in localStorage for debugging
        const logs = JSON.parse(localStorage.getItem('debugLogs') || '[]');
        logs.push(logEntry);
        // Keep only last 100 logs
        if (logs.length > 100) {
            logs.shift();
        }
        localStorage.setItem('debugLogs', JSON.stringify(logs));
    };

    // Initialize logging
    logger('info', 'Application initialized');
    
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
        logger('debug', 'Canvas resized', { width: canvas.width, height: canvas.height });
    }
    resizeCanvas();
    window.addEventListener('resize', resizeCanvas);

    // Check if user is logged in on page load
    const token = localStorage.getItem('token');
    const user = localStorage.getItem('user');
    
    logger('info', 'Checking authentication status', { hasToken: !!token, hasUser: !!user });
    
    if (token && user) {
        try {
            // Verify token is not expired
            const tokenData = JSON.parse(atob(token.split('.')[1]));
            const currentTime = Date.now() / 1000;
            
            if (tokenData.exp > currentTime) {
                logger('info', 'Valid token found, showing dashboard');
                showDashboard();
            } else {
                logger('warn', 'Token expired, clearing auth');
                localStorage.removeItem('token');
                localStorage.removeItem('user');
            }
        } catch (error) {
            logger('error', 'Error parsing token', { error: error.message });
            localStorage.removeItem('token');
            localStorage.removeItem('user');
        }
    }

    // --- Screen Management ---
    function showDashboard() {
        logger('info', 'Switching to dashboard screen');
        authScreen.classList.remove('active');
        dashboardScreen.classList.add('active');
        startAnimation();
        startTransactionUpdates();
    }
    
    function showAuth() {
        logger('info', 'Switching to auth screen');
        dashboardScreen.classList.remove('active');
        authScreen.classList.add('active');
        stopAnimation();
        stopTransactionUpdates();
    }

    // --- Tab Switching ---
    loginTab.addEventListener('click', function() {
        logger('debug', 'Login tab clicked');
        loginTab.classList.add('active');
        signupTab.classList.remove('active');
        loginForm.classList.add('active');
        signupForm.classList.remove('active');
        hideAuthMessage();
    });

    signupTab.addEventListener('click', function() {
        logger('debug', 'Signup tab clicked');
        signupTab.classList.add('active');
        loginTab.classList.remove('active');
        signupForm.classList.add('active');
        loginForm.classList.remove('active');
        hideAuthMessage();
    });

    // --- Auth Message Helper ---
    function showAuthMessage(message, isError = false) {
        logger('debug', 'Showing auth message', { message, isError });
        authMessage.textContent = message;
        authMessage.className = 'auth-message ' + (isError ? 'error' : 'success');
        authMessage.style.display = 'block';
        
        // Auto hide after 5 seconds
        setTimeout(() => {
            hideAuthMessage();
        }, 5000);
    }

    function hideAuthMessage() {
        authMessage.style.display = 'none';
    }

    // --- Sign Up ---
    signupFormElement.addEventListener('submit', async function(e) {
        e.preventDefault();
        logger('info', 'Signup form submitted');
        
        const email = document.getElementById('signupEmail').value;
        const password = document.getElementById('signupPassword').value;
        const confirmPassword = document.getElementById('confirmPassword').value;
        
        // Clear previous messages
        hideAuthMessage();
        
        // Validation
        if (password !== confirmPassword) {
            logger('warn', 'Password mismatch during signup');
            showAuthMessage('Passwords do not match', true);
            return;
        }
        
        if (password.length < 6) {
            logger('warn', 'Password too short during signup');
            showAuthMessage('Password must be at least 6 characters', true);
            return;
        }
        
        // Email validation
        const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
        if (!emailRegex.test(email)) {
            logger('warn', 'Invalid email format during signup');
            showAuthMessage('Please enter a valid email address', true);
            return;
        }
        
        // Show loading state
        const submitBtn = e.target.querySelector('button[type="submit"]');
        const originalText = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span> Creating Account...';
        
        try {
            logger('info', 'Sending signup request', { email });
            
            const response = await fetch('/api/register', {
                method: 'POST',
                headers: { 
                    'Content-Type': 'application/json',
                    'Accept': 'application/json'
                },
                body: JSON.stringify({ email, password })
            });
            
            logger('debug', 'Signup response received', { status: response.status });
            
            const result = await response.json();
            
            if (result.success) {
                logger('info', 'Signup successful', { userId: result.user.id });
                localStorage.setItem('token', result.token);
                localStorage.setItem('user', JSON.stringify(result.user));
                showAuthMessage('Registration successful! Redirecting...', false);
                setTimeout(() => {
                    showDashboard();
                }, 1500);
            } else {
                logger('error', 'Signup failed', { message: result.message });
                showAuthMessage(result.message || 'Registration failed. Please try again.', true);
            }
        } catch (error) {
            logger('error', 'Signup network error', { error: error.message });
            showAuthMessage('Network error. Please check your connection and try again.', true);
        } finally {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalText;
        }
    });

    // --- Login ---
    loginFormElement.addEventListener('submit', async function(e) {
        e.preventDefault();
        logger('info', 'Login form submitted');
        
        const email = document.getElementById('loginEmail').value;
        const password = document.getElementById('loginPassword').value;
        
        // Clear previous messages
        hideAuthMessage();
        
        // Email validation
        const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
        if (!emailRegex.test(email)) {
            logger('warn', 'Invalid email format during login');
            showAuthMessage('Please enter a valid email address', true);
            return;
        }
        
        // Show loading state
        const submitBtn = e.target.querySelector('button[type="submit"]');
        const originalText = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span> Signing In...';
        
        try {
            logger('info', 'Sending login request', { email });
            
            const response = await fetch('/api/login', {
                method: 'POST',
                headers: { 
                    'Content-Type': 'application/json',
                    'Accept': 'application/json'
                },
                body: JSON.stringify({ email, password })
            });
            
            logger('debug', 'Login response received', { status: response.status });
            
            const result = await response.json();
            
            if (result.success) {
                logger('info', 'Login successful', { userId: result.user.id });
                localStorage.setItem('token', result.token);
                localStorage.setItem('user', JSON.stringify(result.user));
                showAuthMessage('Login successful! Redirecting...', false);
                setTimeout(() => {
                    showDashboard();
                }, 1500);
            } else {
                logger('error', 'Login failed', { message: result.message });
                showAuthMessage(result.message || 'Login failed. Please check your credentials.', true);
            }
        } catch (error) {
            logger('error', 'Login network error', { error: error.message });
            showAuthMessage('Network error. Please check your connection and try again.', true);
        } finally {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalText;
        }
    });

    // --- Logout ---
    logoutBtn.addEventListener('click', function() {
        logger('info', 'Logout clicked');
        localStorage.removeItem('token');
        localStorage.removeItem('user');
        showAuth();
        showAuthMessage('You have been logged out', false);
    });

    // --- Modal Handlers ---
    transactionsBtn.addEventListener('click', () => {
        logger('debug', 'Transactions modal opened');
        transactionsModal.classList.add('active');
    });
    
    closeTransactionsBtn.addEventListener('click', () => {
        logger('debug', 'Transactions modal closed');
        transactionsModal.classList.remove('active');
    });
    
    closePaymentBtn.addEventListener('click', () => {
        logger('debug', 'Payment modal closed');
        paymentModal.classList.remove('active');
    });

    depositBtns.forEach(btn => {
        btn.addEventListener('click', function() {
            const amount = this.dataset.amount;
            const durationNum = parseInt(this.dataset.duration);
            let durationText = durationNum < 60 ? `${durationNum} minutes` : 
                              durationNum < 1440 ? `${Math.floor(durationNum / 60)} hours` : 
                              'Monthly';
            
            logger('debug', 'Deposit option selected', { amount, duration: durationText });
            
            paymentAmount.textContent = `${amount} KSH`;
            paymentDuration.textContent = durationText;
            paymentModal.classList.add('active');
        });
    });

    paymentForm.addEventListener('submit', async function(e) {
        e.preventDefault();
        logger('info', 'Payment form submitted');
        
        const phone = phoneNumber.value;
        const amount = paymentAmount.textContent.replace(' KSH', '');
        const token = localStorage.getItem('token');
        
        if (!phone) { 
            logger('warn', 'Payment form - missing phone');
            showAuthMessage('Please enter a valid phone number', true);
            return; 
        }
        
        const submitBtn = e.target.querySelector('button[type="submit"]');
        const originalText = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span> Sending...';

        try {
            logger('info', 'Sending STK push request', { phone, amount });
            
            const response = await fetch('/api/stk-push', {
                method: 'POST',
                headers: { 
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${token}`,
                    'Accept': 'application/json'
                },
                body: JSON.stringify({ phone, amount })
            });
            
            const result = await response.json();
            
            if (result.success) {
                logger('info', 'STK push successful', { phone, amount });
                alert(`STK push sent to ${phone}! Please check your phone.`);
                paymentModal.classList.remove('active');
                paymentForm.reset();
            } else {
                logger('error', 'STK push failed', { message: result.message });
                alert(`Payment failed: ${result.message}`);
            }
        } catch (error) {
            logger('error', 'STK push network error', { error: error.message });
            alert('An error occurred while initiating the payment.');
        } finally {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalText;
        }
    });

    nextGameBtn.addEventListener('click', () => {
        logger('debug', 'Next game button clicked');
        resetAnimation();
    });

    // --- Animation Logic ---
    let animationId, currentMultiplier = 1.00, targetMultiplier = 1.00, animationProgress = 0, transactionInterval;
    
    function generateNewTarget() {
        targetMultiplier = 1.00 + Math.random() * 77.00;
        animationProgress = 0;
        logger('debug', 'New target multiplier generated', { targetMultiplier });
    }
    
    function easeInOutQuad(t) { 
        return t < 0.5 ? 2 * t * t : -1 + (4 - 2 * t) * t; 
    }
    
    function animate() {
        ctx.clearRect(0, 0, canvas.width, canvas.height);
        
        // Draw grid
        ctx.strokeStyle = 'rgba(233, 69, 96, 0.1)';
        ctx.lineWidth = 1;
        
        for (let x = 0; x <= canvas.width; x += 50) { 
            ctx.beginPath(); 
            ctx.moveTo(x, 0); 
            ctx.lineTo(x, canvas.height); 
            ctx.stroke(); 
        }
        
        for (let y = 0; y <= canvas.height; y += 50) { 
            ctx.beginPath(); 
            ctx.moveTo(0, y); 
            ctx.lineTo(canvas.width, y); 
            ctx.stroke(); 
        }
        
        // Update animation
        animationProgress += 0.01;
        if (animationProgress >= 1) { 
            currentMultiplier = targetMultiplier; 
            generateNewTarget(); 
        } else { 
            currentMultiplier = 1.00 + (targetMultiplier - 1.00) * easeInOutQuad(animationProgress); 
        }
        
        // Update display
        multiplierDisplay.textContent = currentMultiplier.toFixed(2) + 'x';
        
        // Draw curve
        ctx.beginPath(); 
        ctx.strokeStyle = '#e94560'; 
        ctx.lineWidth = 3; 
        ctx.filter = 'blur(1px)';
        
        for (let x = 0; x <= canvas.width; x++) { 
            const y = canvas.height - (x * currentMultiplier / 10); 
            if (y < 0) break; 
            if (x === 0) 
                ctx.moveTo(x, y); 
            else 
                ctx.lineTo(x, y); 
        }
        
        ctx.stroke();
        
        // Update airplane position
        const planeX = Math.min(canvas.width * 0.8, canvas.width * currentMultiplier / 10);
        const planeY = Math.max(20, canvas.height - (planeX * currentMultiplier / 10));
        airplaneIcon.style.left = `${planeX}px`; 
        airplaneIcon.style.top = `${planeY}px`;
        
        animationId = requestAnimationFrame(animate);
    }
    
    function startAnimation() { 
        logger('debug', 'Starting animation');
        generateNewTarget(); 
        animate(); 
    }
    
    function stopAnimation() { 
        logger('debug', 'Stopping animation');
        cancelAnimationFrame(animationId); 
    }
    
    function resetAnimation() { 
        logger('debug', 'Resetting animation');
        currentMultiplier = 1.00; 
        generateNewTarget(); 
    }

    // --- Live Transactions ---
    function generateTransaction() {
        const phonePrefix = '+254'; 
        const randomPhone = Math.floor(Math.random() * 900000000) + 100000000;
        const phoneNumber = phonePrefix + randomPhone; 
        const randomAmount = Math.floor(Math.random() * 80000) + 1000;
        return { phone: phoneNumber, amount: randomAmount };
    }
    
    function addTransaction() {
        const transaction = generateTransaction();
        const transactionItem = document.createElement('div'); 
        transactionItem.className = 'transaction-item';
        transactionItem.innerHTML = `
            <div class="phone">${transaction.phone.substring(0, 7)}*** won</div>
            <div class="amount">${transaction.amount} KSH</div>
        `;
        transactionsList.insertBefore(transactionItem, transactionsList.firstChild);
        
        while (transactionsList.children.length > 10) { 
            transactionsList.removeChild(transactionsList.lastChild); 
        }
        
        logger('debug', 'Transaction added', { phone: transaction.phone, amount: transaction.amount });
    }
    
    function startTransactionUpdates() { 
        logger('debug', 'Starting transaction updates');
        for (let i = 0; i < 5; i++) { 
            addTransaction(); 
        } 
        transactionInterval = setInterval(addTransaction, 4000); 
    }
    
    function stopTransactionUpdates() { 
        logger('debug', 'Stopping transaction updates');
        clearInterval(transactionInterval); 
        transactionsList.innerHTML = ''; 
    }

    // --- Debug Helper ---
    window.debugLogs = function() {
        const logs = JSON.parse(localStorage.getItem('debugLogs') || '[]');
        console.table(logs);
        return logs;
    };

    window.clearLogs = function() {
        localStorage.removeItem('debugLogs');
        console.log('Debug logs cleared');
    };

    logger('info', 'Application setup complete');
});
