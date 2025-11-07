# 🎓 Study Group Token Gating

> Create small, exclusive learning groups with access gated by NFTs

## 📋 Overview

Study Group Token Gating is a Clarity smart contract that enables the creation of exclusive learning communities where access is controlled by NFT ownership. Perfect for building premium educational experiences, exclusive study circles, and token-holder communities.

## ✨ Features

- 🔐 **NFT-Gated Access**: Only NFT holders can join study groups
- 👥 **Group Management**: Create and manage study groups with customizable member limits
- 📊 **Activity Tracking**: Track member contributions and group activities
- 🎯 **Member Profiles**: Monitor individual participation and engagement
- 🚀 **Scalable**: Support for multiple groups per member (up to 10)

## 🛠️ Core Functions

### Group Creation
```clarity
(create-study-group name description max-members required-nft-contract required-nft-id)
```

### Group Participation
```clarity
(join-study-group group-id)
(leave-study-group group-id)
(add-contribution group-id description)
```

### Group Management
```clarity
(deactivate-group group-id)
```

## 📖 Usage Instructions

### 1. Deploy the Contract
```bash
clarinet deploy
```

### 2. Create a Study Group
```clarity
(contract-call? .study-group-token-gating create-study-group
  "Advanced DeFi Strategies"
  "Weekly discussions on yield farming and liquidity provision"
  u20
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7.nft-contract
  u1
)
```

### 3. Join a Group (NFT Required)
```clarity
(contract-call? .study-group-token-gating join-study-group u1)
```

### 4. Add Contributions
```clarity
(contract-call? .study-group-token-gating add-contribution 
  u1 
  "Shared yield farming strategy analysis"
)
```

## 🔍 Query Functions

### Get Group Information
```clarity
(contract-call? .study-group-token-gating get-study-group u1)
```

### Check Member Status
```clarity
(contract-call? .study-group-token-gating get-member-info u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### View Member's Groups
```clarity
(contract-call? .study-group-token-gating get-member-groups 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## 🏗️ Data Structure

### Study Group
- **name**: Group identifier (max 50 chars)
- **description**: Group purpose (max 200 chars)
- **creator**: Group founder's principal
- **max-members**: Maximum group size
- **current-members**: Current member count
- **required-nft-contract**: NFT contract for gating
- **required-nft-id**: Specific NFT ID required
- **created-at**: Creation block height
- **is-active**: Group status

### Member Profile
- **joined-at**: Join timestamp
- **contributions**: Total contributions made
- **last-activity**: Most recent activity

## 🚨 Error Codes

| Code | Description |
|------|------------|
| u100 | Owner only operation |
| u101 | Resource not found |
| u102 | Unauthorized access |
| u103 | Resource already exists |
| u104 | Invalid NFT |
| u105 | Group is full |
| u106 | Already a member |

## 🎯 Use Cases

- 🎓 **Educational Communities**: Exclusive courses for NFT holders
- 💼 **Professional Networks**: Industry-specific groups for token holders
- 🎮 **Gaming Guilds**: Strategy groups for game NFT owners
- 💰 **Investment Clubs**: DeFi discussions for specific token holders
- 🎨 **Creative Collectives**: Artist communities gated by art NFTs

## 📈 Benefits

- **Quality Control**: NFT requirements ensure committed participants
- **Exclusivity**: Limited access creates value for token holders
- **Engagement**: Contribution tracking gamifies participation
- **Transparency**: All activities recorded on-chain
- **Flexibility**: Configurable group sizes and requirements

## 🔒 Security Features

- NFT ownership verification before group access
- Creator-only group management controls
- Member limit enforcement
- Activity timestamp validation
- Secure principal-based access control

## 📝 Development

Built with Clarinet for Stacks blockchain. Requires NFT contracts implementing the `study-group-nft-trait` for ownership verification.

## 🌟 Getting Started

1. Clone the repository
2. Install Clarinet
3. Deploy your NFT contract
4. Deploy the study group contract
5. Create your first exclusive learning community!

---

*Ready to build exclusive learning communities? Start gating your study groups today!* 🚀
