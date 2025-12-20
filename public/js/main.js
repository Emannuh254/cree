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
