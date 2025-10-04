# 💼 Freelancer Escrow Payment Contract

A secure smart contract for freelance payments built on the Stacks blockchain using Clarity. This contract acts as a trusted intermediary between clients and freelancers, ensuring fair payment for completed work.

## 🚀 Features

- **💰 Secure Escrow**: Funds are held safely until work is completed and approved
- **⭐ Reputation System**: Track user ratings and project completion history  
- **🔄 Dispute Resolution**: Built-in arbitration system for conflicts
- **💸 Platform Fees**: Configurable fee collection for platform sustainability
- **📋 Project Management**: Complete lifecycle from creation to completion
- **🛡️ Multi-Status Tracking**: Comprehensive project status management

## 📊 Project Status Flow

```
Created → Funded → Work Submitted → Approved/Disputed → Resolved
```

## 🔧 Core Functions

### For Clients 👔

- `create-project` - Create a new project with freelancer and payment details
- `fund-project` - Deposit STX tokens into escrow
- `approve-work` - Approve completed work and release payment
- `initiate-dispute` - Start dispute resolution if needed
- `cancel-project` - Cancel unfunded or funded projects

### For Freelancers 💻

- `submit-work` - Submit completed work with deliverables
- `initiate-dispute` - Start dispute resolution if needed

### For Platform Owners 🏢

- `resolve-dispute` - Arbitrate disputes between parties
- `set-platform-fee-rate` - Configure platform fee percentage

## 📖 Usage Guide

### 1. Creating a Project

```clarity
(contract-call? .freelancer-escrow-payment-contract create-project 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; freelancer address
  u1000000                                        ;; amount in microSTX
  "Build a website landing page")                 ;; project description
```

### 2. Funding the Project

```clarity
(contract-call? .freelancer-escrow-payment-contract fund-project u1) ;; project-id
```

### 3. Submitting Work

```clarity
(contract-call? .freelancer-escrow-payment-contract submit-work 
  u1                                              ;; project-id
  "Website completed: https://example.com/demo")  ;; deliverable details
```

### 4. Approving Work

```clarity
(contract-call? .freelancer-escrow-payment-contract approve-work 
  u1  ;; project-id
  u5) ;; rating (1-5 stars)
```

## 🎯 Contract Constants

| Constant | Value | Description |
|----------|-------|-------------|
| `status-created` | 0 | Project created but not funded |
| `status-funded` | 1 | Project funded and ready for work |
| `status-work-submitted` | 2 | Freelancer submitted deliverables |
| `status-approved` | 3 | Client approved work, payment released |
| `status-disputed` | 4 | Dispute initiated by either party |
| `status-resolved` | 5 | Dispute resolved by arbitrator |
| `status-cancelled` | 6 | Project cancelled |

## 💡 Read-Only Functions

- `get-project` - Retrieve project details
- `get-project-payment` - Get payment information
- `get-dispute` - View dispute details
- `get-user-reputation` - Check user reputation stats
- `get-platform-fee-rate` - Current platform fee percentage
- `calculate-platform-fee` - Calculate fee for given amount
- `get-user-average-rating` - User's average rating

## 🔐 Security Features

- **Access Control**: Functions restricted to appropriate parties
- **Amount Validation**: Prevents zero or invalid payments
- **Status Checks**: Ensures valid state transitions
- **Double-spend Protection**: Prevents duplicate funding
- **Reputation Tracking**: Builds trust through historical data

## 💳 Fee Structure

- Default platform fee: 2.5% (250 basis points)
- Fees are deducted from freelancer payments
- Platform owner can adjust fee rate (max 10%)

## 🛠️ Development Setup

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm/yarn

### Installation

```bash
git clone <repository-url>
cd freelancer-escrow-payment-contract
clarinet check
```

### Testing

```bash
npm test
```

### Deployment

```bash
clarinet deploy --network testnet
```

## 📝 Example Workflow

1. **Client** creates project: `create-project`
2. **Client** funds escrow: `fund-project` 
3. **Freelancer** completes work: `submit-work`
4. **Client** reviews and approves: `approve-work`
5. **Smart Contract** releases payment automatically
6. **Both parties** build reputation through ratings

## ⚠️ Important Notes

- All amounts are in microSTX (1 STX = 1,000,000 microSTX)
- Disputes must be initiated within 144 blocks of work submission
- Platform fees are automatically deducted on payment release
- Reputation scores help users make informed decisions

## 🤝 Contributing

Contributions are welcome! Please feel free to submit issues and pull requests.

## 📄 License

This project is open source and available under the MIT License.

---

*Built with ❤️ for the freelance community on Stacks blockchain*
