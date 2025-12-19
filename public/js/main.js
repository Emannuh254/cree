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
    const predictBtn = document.getElementById('predictBtn');
    const depositItems = document.querySelectorAll('.deposit-item');
    const paymentModal = document.getElementById('paymentModal');
    const closePaymentBtn = document.getElementById('closePaymentBtn');
    const paymentForm = document.getElementById('paymentForm');
    const paymentAmount = document.getElementById('paymentAmount');
    const paymentDuration = document.getElementById('paymentDuration');
    const phoneNumber = document.getElementById('phoneNumber');
    const currentDateElement = document.getElementById('currentDate');
    const currentTimeElement = document.getElementById('currentTime');
    const graphVideo = document.getElementById('graphVideo');
    const processingModal = document.getElementById('processingModal');
    const processingTimer = document.getElementById('processingTimer');
    const livePaymentsList = document.getElementById('livePaymentsList');
    
    // Menu elements
    const menuButton = document.getElementById('menuButton');
    const menuDropdown = document.getElementById('menuDropdown');
    const paymentMenuBtn = document.getElementById('paymentMenuBtn');
    const supportedWebsitesBtn = document.getElementById('supportedWebsitesBtn');
    const accountSettingsBtn = document.getElementById('accountSettingsBtn');
    
    // Modal elements
    const accountSettingsModal = document.getElementById('accountSettingsModal');
    const closeSettingsBtn = document.getElementById('closeSettingsBtn');
    const supportedWebsitesModal = document.getElementById('supportedWebsitesModal');
    const closeWebsitesBtn = document.getElementById('closeWebsitesBtn');
    const depositNowBtn = document.getElementById('depositNowBtn');
    
    // User display elements
    const userEmail = document.getElementById('userEmail');
    const settingsEmail = document.getElementById('settingsEmail');
    
    // Transaction ticker
    const tickerContent = document.getElementById('tickerContent');
    
    // Stats elements
    const activePlayersElement = document.getElementById('activePlayers');
    const roundsTodayElement = document.getElementById('roundsToday');
    const verifiedRTPElement = document.getElementById('verifiedRTP');
    const highestMultiplierElement = document.getElementById('highestMultiplier');
    const averageCrashElement = document.getElementById('averageCrash');
    const todayPlusElement = document.getElementById('todayPlus');
    
    // Store the selected amount globally
    let selectedAmount = 50; // Default amount
    
    // --- Initial Setup ---
    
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
        
        // Display user email
        const userData = JSON.parse(localStorage.getItem('user') || '{}');
        if (userData.email) {
            userEmail.textContent = userData.email;
            settingsEmail.textContent = userData.email;
        }
        
        updateCurrentTime();
        updateCurrentDate();
        setInterval(updateCurrentTime, 1000);
        setInterval(updateCurrentDate, 60000); // Update date every minute
        
        // Start live payments updates
        startLivePaymentsUpdates();
        
        // Start transaction ticker
        startTransactionTicker();
        
        // Start stats updates
        startStatsUpdates();
        
        // Ensure video plays
        if (graphVideo) {
            graphVideo.play().catch(e => {
                logger('warn', 'Video autoplay failed', { error: e.message });
            });
        }
    }
    
    function showAuth() {
        logger('info', 'Switching to auth screen');
        dashboardScreen.classList.remove('active');
        authScreen.classList.add('active');
        stopLivePaymentsUpdates();
        stopStatsUpdates();
        stopTransactionTicker();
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

    // --- Menu Dropdown ---
    menuButton.addEventListener('click', function() {
        menuDropdown.classList.toggle('active');
    });
    
    // Close menu when clicking outside
    document.addEventListener('click', function(event) {
        if (!menuButton.contains(event.target) && !menuDropdown.contains(event.target)) {
            menuDropdown.classList.remove('active');
        }
    });
    
    // Menu item handlers
    paymentMenuBtn.addEventListener('click', function() {
        menuDropdown.classList.remove('active');
        // Scroll to payment options
        document.querySelector('.deposit-container').scrollIntoView({ 
            behavior: 'smooth' 
        });
    });
    
    supportedWebsitesBtn.addEventListener('click', function() {
        menuDropdown.classList.remove('active');
        supportedWebsitesModal.classList.add('active');
    });
    
    accountSettingsBtn.addEventListener('click', function() {
        menuDropdown.classList.remove('active');
        accountSettingsModal.classList.add('active');
    });
    
    // Modal close handlers
    closeSettingsBtn.addEventListener('click', function() {
        accountSettingsModal.classList.remove('active');
    });
    
    closeWebsitesBtn.addEventListener('click', function() {
        supportedWebsitesModal.classList.remove('active');
    });
    
    depositNowBtn.addEventListener('click', function() {
        accountSettingsModal.classList.remove('active');
        // Scroll to payment options
        document.querySelector('.deposit-container').scrollIntoView({ 
            behavior: 'smooth' 
        });
    });
    
    // Close modals when clicking outside
    window.addEventListener('click', function(event) {
        if (event.target === accountSettingsModal) {
            accountSettingsModal.classList.remove('active');
        }
        if (event.target === supportedWebsitesModal) {
            supportedWebsitesModal.classList.remove('active');
        }
    });

    // --- Predict Button ---
    predictBtn.addEventListener('click', function() {
        logger('info', 'Predict button clicked');
        // Scroll to payment options
        document.querySelector('.deposit-container').scrollIntoView({ 
            behavior: 'smooth' 
        });
    });

    // --- Deposit Items ---
    depositItems.forEach(item => {
        const btn = item.querySelector('.btn-deposit');
        btn.addEventListener('click', function() {
            const amount = item.dataset.amount;
            const duration = item.dataset.duration;
            let durationText = duration < 60 ? `${duration} minutes` : 
                              duration < 1440 ? `${Math.floor(duration / 60)} hours` : 
                              'Monthly';
            
            // Store the selected amount globally
            selectedAmount = parseInt(amount, 10);
            
            logger('debug', 'Deposit option selected', { amount: selectedAmount, duration: durationText });
            
            paymentAmount.textContent = `${amount} KSH`;
            paymentDuration.textContent = durationText;
            paymentModal.classList.add('active');
        });
    });

    // --- Modal Handlers ---
    closePaymentBtn.addEventListener('click', () => {
        logger('debug', 'Payment modal closed');
        paymentModal.classList.remove('active');
    });

    paymentForm.addEventListener('submit', async function(e) {
        e.preventDefault();
        logger('info', 'Payment form submitted');
        
        const phone = phoneNumber.value;
        const token = localStorage.getItem('token');
        
        // Use the globally stored amount instead of extracting from text
        const amount = selectedAmount;
        
        logger('debug', 'Payment details', { phone, amount });
        
        if (!phone) { 
            logger('warn', 'Payment form - missing phone');
            showAuthMessage('Please enter a valid phone number', true);
            return; 
        }
        
        // Validate phone number (should be 7-9 digits)
        if (!/^[0-9]{7,9}$/.test(phone)) {
            logger('warn', 'Payment form - invalid phone format');
            showAuthMessage('Please enter a valid phone number (7-9 digits)', true);
            return;
        }
        
        if (!amount || amount <= 0) {
            logger('warn', 'Payment form - invalid amount');
            showAuthMessage('Invalid amount. Please select a deposit option again.', true);
            return;
        }
        
        const submitBtn = e.target.querySelector('button[type="submit"]');
        const originalText = submitBtn.innerHTML;
        submitBtn.disabled = true;
        submitBtn.innerHTML = '<span class="spinner"></span> Processing...';

        try {
            logger('info', 'Sending STK push request', { phone, amount });
            
            const response = await fetch('/api/stk-push', {
                method: 'POST',
                headers: { 
                    'Content-Type': 'application/json',
                    'Authorization': `Bearer ${token}`,
                    'Accept': 'application/json'
                },
                body: JSON.stringify({ phoneNumber: phone, amount })
            });
            
            logger('debug', 'STK push response received', { status: response.status });
            
            const result = await response.json();
            
            if (result.success) {
                logger('info', 'STK push successful', { phone, amount });
                
                // Close payment modal
                paymentModal.classList.remove('active');
                paymentForm.reset();
                
                // Show processing modal
                processingModal.classList.add('active');
                
                // Start countdown timer
                let seconds = 30;
                processingTimer.textContent = seconds;
                
                const countdownInterval = setInterval(() => {
                    seconds--;
                    processingTimer.textContent = seconds;
                    
                    if (seconds <= 0) {
                        clearInterval(countdownInterval);
                        processingModal.classList.remove('active');
                    }
                }, 1000);
                
                // Auto-close after 30 seconds
                setTimeout(() => {
                    processingModal.classList.remove('active');
                }, 30000);
                
            } else {
                logger('error', 'STK push failed', { message: result.message });
                showAuthMessage(`Payment failed: ${result.message}`, true);
            }
        } catch (error) {
            logger('error', 'STK push network error', { error: error.message });
            showAuthMessage('An error occurred while initiating the payment. Please try again.', true);
        } finally {
            submitBtn.disabled = false;
            submitBtn.innerHTML = originalText;
        }
    });

    // --- Update Current Time (Kenyan Timezone) ---
    function updateCurrentTime() {
        const now = new Date();
        // Convert to Kenyan timezone (EAT - UTC+3)
        const kenyanTime = new Date(now.toLocaleString("en-US", {timeZone: "Africa/Nairobi"}));
        
        const hours = kenyanTime.getHours().toString().padStart(2, '0');
        const minutes = kenyanTime.getMinutes().toString().padStart(2, '0');
        const seconds = kenyanTime.getSeconds().toString().padStart(2, '0');
        
        currentTimeElement.textContent = `${hours}:${minutes}:${seconds}`;
    }

    function updateCurrentDate() {
        const now = new Date();
        // Convert to Kenyan timezone (EAT - UTC+3)
        const kenyanTime = new Date(now.toLocaleString("en-US", {timeZone: "Africa/Nairobi"}));
        
        const day = kenyanTime.getDate();
        const month = kenyanTime.getMonth() + 1;
        const year = kenyanTime.getFullYear();
        const hours = kenyanTime.getHours().toString().padStart(2, '0');
        const minutes = kenyanTime.getMinutes().toString().padStart(2, '0');
        
        currentDateElement.textContent = `${hours}:${minutes} - ${day}/${month}/${year}`;
    }

    // --- Transaction Ticker ---
    let tickerInterval;
    
    function generateTransactionMessage() {
        const messages = [
            "User won 2500 KSH with 3.5x multiplier",
            "New player joined the game",
            "Prediction accuracy at 87% this hour",
            "Jackpot of 10000 KSH claimed",
            "Server performance: 99.9% uptime",
            "Over 500 active predictions in the last hour",
            "User achieved 10x multiplier streak",
            "New payment system integration successful",
            "Mobile app usage increased by 35%",
            "Weekly tournament starting soon"
        ];
        
        return messages[Math.floor(Math.random() * messages.length)];
    }
    
    function addTickerItem() {
        const message = generateTransactionMessage();
        const tickerItem = document.createElement('div');
        tickerItem.className = 'ticker-item';
        tickerItem.textContent = message;
        
        tickerContent.appendChild(tickerItem);
        
        // Keep only the last 10 items
        while (tickerContent.children.length > 10) {
            tickerContent.removeChild(tickerContent.firstChild);
        }
    }
    
    function startTransactionTicker() {
        logger('debug', 'Starting transaction ticker');
        
        // Add initial items
        for (let i = 0; i < 5; i++) {
            addTickerItem();
        }
        
        // Add new item every 6 seconds
        tickerInterval = setInterval(addTickerItem, 6000);
    }
    
    function stopTransactionTicker() {
        logger('debug', 'Stopping transaction ticker');
        clearInterval(tickerInterval);
        tickerContent.innerHTML = '';
    }

    // --- Live Payments ---
    let livePaymentsInterval;
    
    function generateLivePayment() {
        // Generate random phone number with +254 prefix and random last 3 digits
        const randomSuffix = Math.floor(Math.random() * 900) + 100;
        const phone = `+254...${randomSuffix}`;
        
        // Generate random amount between 100 and 40000
        const randomAmount = Math.floor(Math.random() * 39900) + 100;
        
        return { phone, amount: randomAmount };
    }
    
    function addLivePayment() {
        const payment = generateLivePayment();
        const paymentItem = document.createElement('div'); 
        paymentItem.className = 'live-payment-item';
        paymentItem.innerHTML = `
            <div class="phone">${payment.phone} won</div>
            <div class="amount">KSH ${payment.amount.toLocaleString()}</div>
        `;
        
        // Add to the top of the list
        if (livePaymentsList.firstChild) {
            livePaymentsList.insertBefore(paymentItem, livePaymentsList.firstChild);
        } else {
            livePaymentsList.appendChild(paymentItem);
        }
        
        // Keep only the last 10 payments
        while (livePaymentsList.children.length > 10) { 
            livePaymentsList.removeChild(livePaymentsList.lastChild); 
        }
        
        logger('debug', 'Live payment added', { phone: payment.phone, amount: payment.amount });
    }
    
    function startLivePaymentsUpdates() { 
        logger('debug', 'Starting live payments updates');
        
        // Add initial payments
        for (let i = 0; i < 5; i++) { 
            addLivePayment(); 
        } 
        
        // Add new payment every 6 seconds
        livePaymentsInterval = setInterval(addLivePayment, 6000); 
    }
    
    function stopLivePaymentsUpdates() { 
        logger('debug', 'Stopping live payments updates');
        clearInterval(livePaymentsInterval); 
        livePaymentsList.innerHTML = ''; 
    }

    // --- Stats Updates ---
    let statsInterval;
    
    function updateStats() {
        // Generate random stats
        const activePlayers = Math.floor(Math.random() * 500) + 700;
        const roundsToday = Math.floor(Math.random() * 5000) + 6000;
        const verifiedRTP = (Math.random() * 2 + 96).toFixed(2);
        const highestMultiplier = Math.floor(Math.random() * 5000) + 7000;
        const averageCrash = (Math.random() * 2 + 1.5).toFixed(2);
        const todayPlus = Math.floor(Math.random() * 30000) + 60000;
        
        // Update DOM elements
        activePlayersElement.textContent = activePlayers.toLocaleString();
        roundsTodayElement.textContent = roundsToday.toLocaleString();
        verifiedRTPElement.textContent = `${verifiedRTP}%`;
        highestMultiplierElement.textContent = `${highestMultiplier.toLocaleString()}x`;
        averageCrashElement.textContent = `${averageCrash}x`;
        todayPlusElement.textContent = `${todayPlus.toLocaleString()}x+`;
        
        logger('debug', 'Stats updated');
    }
    
    function startStatsUpdates() {
        logger('debug', 'Starting stats updates');
        
        // Initial update
        updateStats();
        
        // Update every 10 seconds
        statsInterval = setInterval(updateStats, 10000);
    }
    
    function stopStatsUpdates() {
        logger('debug', 'Stopping stats updates');
        clearInterval(statsInterval);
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
