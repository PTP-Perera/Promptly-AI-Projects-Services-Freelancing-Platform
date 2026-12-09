import React from 'react';
import { CreditCard, ShieldCheck, CheckCircle2, AlertTriangle, Clock, Landmark, Wallet } from 'lucide-react';

export const DEMO_TEST_CARDS = [
  {
    id: 'visa-success',
    label: 'Visa · Approved',
    brand: 'VISA',
    holder: 'Marcus Vance',
    number: '4242 4242 4242 4242',
    expiry: '08/29',
    cvc: '424',
    outcome: 'Completed',
    badgeClass: 'badge-emerald',
    hint: 'Approves instantly & updates contract balance',
  },
  {
    id: 'mc-success',
    label: 'Mastercard · Approved',
    brand: 'MASTERCARD',
    holder: 'Dr. Hannah Cole',
    number: '5555 5555 5555 4444',
    expiry: '11/28',
    cvc: '555',
    outcome: 'Completed',
    badgeClass: 'badge-emerald',
    hint: 'Approves instantly via Stripe sandbox',
  },
  {
    id: 'amex-pending',
    label: 'Amex · Pending Hold',
    brand: 'AMEX',
    holder: 'Claire Sterling',
    number: '3782 8224 6310 005',
    expiry: '04/28',
    cvc: '8431',
    outcome: 'Pending',
    badgeClass: 'badge-amber',
    hint: 'Records Pending escrow (Admin can settle)',
  },
  {
    id: 'visa-decline',
    label: 'Visa · Declined',
    brand: 'VISA',
    holder: 'Test Declined Card',
    number: '4000 0000 0000 0002',
    expiry: '02/27',
    cvc: '000',
    outcome: 'Failed',
    badgeClass: 'badge-rose',
    hint: 'Simulates issuer decline (balance unchanged)',
  },
];

export function detectCardBrand(num = '') {
  const digits = num.replace(/\D/g, '');
  if (digits.startsWith('4')) return 'VISA';
  if (/^5[1-5]/.test(digits)) return 'MASTERCARD';
  if (/^3[47]/.test(digits)) return 'AMEX';
  return 'CARD';
}

export function formatCardNumber(raw = '') {
  const digits = raw.replace(/\D/g, '').slice(0, 16);
  return digits.replace(/(\d{4})(?=\d)/g, '$1 ');
}

export function getCardOutcome(cardNumber = '') {
  const digits = cardNumber.replace(/\D/g, '');
  if (digits === '4000000000000002') return 'Failed';
  if (digits === '378282246310005') return 'Pending';
  return 'Completed';
}

export function buildCardSummary(paymentMethod, card) {
  if (paymentMethod === 'Stripe' || paymentMethod === 'Credit Card') {
    const digits = (card.number || '').replace(/\D/g, '');
    const last4 = digits.slice(-4) || '4242';
    return `${detectCardBrand(card.number)} •••• ${last4}`;
  }
  if (paymentMethod === 'Bank Transfer') return 'SEPA / SWIFT Demo Wire •••• 8841';
  if (paymentMethod === 'PayPal') return 'PayPal Sandbox (buyer@demo.promptly.ai)';
  if (paymentMethod === 'Crypto') return 'USDC Demo Escrow (0x71C...9A4E)';
  return paymentMethod;
}

/**
 * Reusable Demonstration Payment Gateway panel.
 * Supports Stripe / Credit Card (with live dark card preview + 1-click demo test cards),
 * Bank Transfer, PayPal, and Crypto sandbox details.
 */
export default function DemoPaymentGateway({
  paymentMethod,
  onChangeMethod,
  card,
  onChangeCard,
  allowPendingAndFailed = true,
}) {
  const isCardMethod = paymentMethod === 'Stripe' || paymentMethod === 'Credit Card';
  const brand = detectCardBrand(card.number);
  const outcome = isCardMethod ? getCardOutcome(card.number) : 'Completed';

  const cardsToShow = allowPendingAndFailed
    ? DEMO_TEST_CARDS
    : DEMO_TEST_CARDS.filter((c) => c.outcome !== 'Pending');

  function applyDemoCard(preset) {
    onChangeCard({
      holder: preset.holder,
      number: preset.number,
      expiry: preset.expiry,
      cvc: preset.cvc,
    });
  }

  return (
    <div className="demo-gateway-box">
      <div className="flex-between flex-wrap" style={{ marginBottom: 14 }}>
        <span className="dark-pill">
          <ShieldCheck size={12} /> Demo Payment Gateway · Sandbox Mode
        </span>
        <span className="text-xs text-muted">No real card is charged</span>
      </div>

      {/* Payment Method Selector */}
      <div className="field mb-3">
        <label>Payment Method</label>
        <div className="gateway-method-grid">
          {['Stripe', 'Credit Card', 'Bank Transfer', 'PayPal', 'Crypto'].map((m) => (
            <button
              key={m}
              type="button"
              className={`chip ${paymentMethod === m ? 'active' : ''}`}
              style={{ justifyContent: 'center', height: 34 }}
              onClick={() => onChangeMethod(m)}
            >
              {m === 'Bank Transfer' ? (
                <Landmark size={13} />
              ) : m === 'Crypto' || m === 'PayPal' ? (
                <Wallet size={13} />
              ) : (
                <CreditCard size={13} />
              )}
              {m}
            </button>
          ))}
        </div>
      </div>

      {isCardMethod ? (
        <>
          {/* One-Click Demo Test Card Presets */}
          <div className="mb-3">
            <div className="text-xs font-bold text-secondary" style={{ marginBottom: 8 }}>
              Click a Demonstration Test Card to Auto-Fill:
            </div>
            <div className="demo-card-presets">
              {cardsToShow.map((preset) => {
                const isSelected = card.number.replace(/\D/g, '') === preset.number.replace(/\D/g, '');
                return (
                  <button
                    key={preset.id}
                    type="button"
                    className={`demo-card-preset ${isSelected ? 'selected' : ''}`}
                    onClick={() => applyDemoCard(preset)}
                  >
                    <div className="flex-between" style={{ width: '100%' }}>
                      <span className="font-bold text-xs">{preset.label}</span>
                      <span className={`badge ${preset.badgeClass}`} style={{ fontSize: '0.66rem', padding: '2px 7px' }}>
                        {preset.outcome}
                      </span>
                    </div>
                    <div className="mono text-xs text-muted" style={{ marginTop: 4 }}>
                      {preset.number} · {preset.expiry} · CVC {preset.cvc}
                    </div>
                  </button>
                );
              })}
            </div>
          </div>

          {/* Live Visual Credit Card Preview */}
          <div className="virtual-card mb-3">
            <div className="flex-between">
              <span className="virtual-card-chip" />
              <span className="virtual-card-brand mono">{brand}</span>
            </div>
            <div className="virtual-card-number mono">
              {card.number || '•••• •••• •••• ••••'}
            </div>
            <div className="flex-between">
              <div>
                <div className="virtual-card-label">CARDHOLDER</div>
                <div className="virtual-card-val">{card.holder || 'FULL NAME'}</div>
              </div>
              <div style={{ textAlign: 'right' }}>
                <div className="virtual-card-label">EXPIRES</div>
                <div className="virtual-card-val mono">{card.expiry || 'MM/YY'}</div>
              </div>
            </div>
          </div>

          {/* Card Input Fields */}
          <div className="grid-form-2 mb-3">
            <div className="field" style={{ gridColumn: '1 / -1' }}>
              <label>Card Number *</label>
              <input
                className="input mono"
                required
                maxLength={19}
                placeholder="4242 4242 4242 4242"
                value={card.number}
                onChange={(e) => onChangeCard({ ...card, number: formatCardNumber(e.target.value) })}
              />
            </div>
            <div className="field">
              <label>Cardholder Name *</label>
              <input
                className="input"
                required
                placeholder="Marcus Vance"
                value={card.holder}
                onChange={(e) => onChangeCard({ ...card, holder: e.target.value })}
              />
            </div>
            <div className="grid-form-2" style={{ gap: 10 }}>
              <div className="field">
                <label>Expiry *</label>
                <input
                  className="input mono"
                  required
                  maxLength={5}
                  placeholder="MM/YY"
                  value={card.expiry}
                  onChange={(e) => onChangeCard({ ...card, expiry: e.target.value })}
                />
              </div>
              <div className="field">
                <label>CVC *</label>
                <input
                  className="input mono"
                  required
                  maxLength={4}
                  placeholder="424"
                  value={card.cvc}
                  onChange={(e) => onChangeCard({ ...card, cvc: e.target.value.replace(/\D/g, '').slice(0, 4) })}
                />
              </div>
            </div>
          </div>

          {/* Outcome preview banner */}
          {outcome === 'Completed' && (
            <div className="gateway-status-note ok">
              <CheckCircle2 size={14} /> Sandbox card will authorize immediately (PaymentStatus = Completed).
            </div>
          )}
          {outcome === 'Pending' && (
            <div className="gateway-status-note warn">
              <Clock size={14} /> Sandbox card simulates a Pending bank hold (Admin Console can settle it live).
            </div>
          )}
          {outcome === 'Failed' && (
            <div className="gateway-status-note err">
              <AlertTriangle size={14} /> Sandbox card simulates an issuer decline (PaymentStatus = Failed).
            </div>
          )}
        </>
      ) : paymentMethod === 'Bank Transfer' ? (
        <div className="card" style={{ padding: 14, background: 'var(--bg-page)' }}>
          <div className="font-bold text-xs mb-3" style={{ color: 'var(--accent-text)' }}>
            DEMONSTRATION WIRE TRANSFER INSTRUCTIONS
          </div>
          <div className="fee-row">
            <span>Beneficiary</span>
            <strong>Promptly Escrow Ltd (Demo)</strong>
          </div>
          <div className="fee-row">
            <span>Demo IBAN</span>
            <strong className="mono">GB29 NHRD 6016 1331 9268 19</strong>
          </div>
          <div className="fee-row">
            <span>BIC / SWIFT</span>
            <strong className="mono">NHRDGB2LXXX</strong>
          </div>
        </div>
      ) : paymentMethod === 'PayPal' ? (
        <div className="card" style={{ padding: 14, background: 'var(--bg-page)' }}>
          <div className="font-bold text-xs mb-2" style={{ color: 'var(--accent-text)' }}>
            PAYPAL SANDBOX ACCOUNT (DEMO)
          </div>
          <div className="text-xs text-secondary">
            Connected Demo Buyer: <strong className="mono" style={{ color: 'var(--ink-primary)' }}>buyer@demo.promptly.ai</strong> · Instant authorization enabled.
          </div>
        </div>
      ) : (
        <div className="card" style={{ padding: 14, background: 'var(--bg-page)' }}>
          <div className="font-bold text-xs mb-2" style={{ color: 'var(--accent-text)' }}>
            DEMO USDC ESCROW WALLET (BASE TESTNET)
          </div>
          <div className="mono text-xs" style={{ color: 'var(--ink-primary)', wordBreak: 'break-all' }}>
            0x71C7656EC7ab88b098defB751B7401B5f6d89A4E
          </div>
        </div>
      )}
    </div>
  );
}
