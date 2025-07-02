# DeFi Credit Score System
A decentralized credit scoring system built on Stacks blockchain that tracks and manages user creditworthiness based on loan repayment history.

## 🚀 Features

- Automated credit score calculation
- Loan request and repayment tracking
- On-chain credit history
- Admin controls for score management
- Real-time user statistics

## 🛠️ Technical Details

### Security Features
- Input validation for all public functions
- Access control for admin functions
- Score boundaries enforcement
- Secure state management

### Optimizations
- Efficient data storage using maps
- Optimized score calculation logic
- Gas-efficient operations

## 📋 Usage Instructions

1. Initialize credit score
```clarity
(contract-call? .defi-credit-score initialize-credit-score)
```

2. Request a loan
```clarity
(contract-call? .defi-credit-score request-loan u1000 u86400)
```

3. Repay a loan
```clarity
(contract-call? .defi-credit-score repay-loan u1)
```

## 🧪 Testing

Run tests using Clarinet:
```bash
clarinet test
```

## 💻 UI Components

### Suggested UI Features:
1. Credit Score Dashboard
   - Visual score display
   - Loan history
   - Repayment statistics
2. Loan Request Form
   - Amount input
   - Duration selector
   - Current score display
3. Repayment Portal
   - Active loans list
   - Repayment interface
   - Due date tracking

## 🔄 Git Information

