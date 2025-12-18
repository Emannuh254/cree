document.addEventListener('DOMContentLoaded', function() {
    // DOM Elements
    const loginScreen = document.getElementById('loginScreen');
    const dashboardScreen = document.getElementById('dashboardScreen');
    const loginForm = document.getElementById('loginForm');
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

    // Check if user is logged in on page load
    const user = JSON.parse(localStorage.getItem('user'));
    if (user) {
        showDashboard();
    }

    // --- Screen Management ---
    function showDashboard() {
        loginScreen.classList.remove('active');
        dashboardScreen.classList.add('active');
        startAnimation();
        startTransactionUpdates();
    }
    function showLogin() {
        dashboardScreen.classList.remove('active');
        loginScreen.classList.add('active');
        stopAnimation();
        stopTransactionUpdates();
    }

    // --- Login & Logout ---
    loginForm.addEventListener('submit', async function(e) {
        e.preventDefault();
        const email = document.getElementById('email').value;
        const password = document.getElementById('password').value;
        
        try {
            const response = await fetch('/api/login', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({ email, password })
            });
            const result = await response.json();
            if (result.success) {
                localStorage.setItem('user', JSON.stringify(result.user));
                showDashboard();
            } else {
                alert(`Login failed: ${result.message}`);
            }
        } catch (error) {
            console.error('Login error:', error);
            alert('An error occurred during login.');
        }
    });

    logoutBtn.addEventListener('click', function() {
        localStorage.removeItem('user');
        showLogin();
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
        if (!phone) { alert('Please enter a valid phone number'); return; }
        
        const submitBtn = e.target.querySelector('button[type="submit"]');
        submitBtn.disabled = true;
        submitBtn.textContent = 'Sending...';

        try {
            const response = await fetch('/api/stk-push', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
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
});
