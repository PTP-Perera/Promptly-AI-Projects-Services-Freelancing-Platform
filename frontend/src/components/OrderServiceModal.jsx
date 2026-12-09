import React, { useEffect, useState } from 'react';
import { X, ShoppingBag, Clock, ShieldCheck, CreditCard, BadgeCheck } from 'lucide-react';
import { apiFetch, formatMoney } from '../api/client';
import DemoPaymentGateway, {
  DEMO_TEST_CARDS,
  getCardOutcome,
  buildCardSummary,
} from './DemoPaymentGateway';

export default function OrderServiceModal({ service, user, onClose, onSuccess, notify }) {
  const [orderNotes, setOrderNotes] = useState('');
  const [payNow, setPayNow] = useState(true);
  const [paymentMethod, setPaymentMethod] = useState('Stripe');
  const [demoCard, setDemoCard] = useState({
    holder: user?.DisplayName || DEMO_TEST_CARDS[0].holder,
    number: DEMO_TEST_CARDS[0].number,
    expiry: DEMO_TEST_CARDS[0].expiry,
    cvc: DEMO_TEST_CARDS[0].cvc,
  });
  const [gatewayError, setGatewayError] = useState('');
  const [feePreview, setFeePreview] = useState(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (!service?.BasePrice) return;
    apiFetch(`/api/workflows/payments/fee-preview?amount=${Number(service.BasePrice)}`)
      .then(setFeePreview)
      .catch(() => {});
  }, [service?.BasePrice]);

  async function handleCheckout(e) {
    e.preventDefault();
    setGatewayError('');
    setBusy(true);
    try {
      if (payNow) {
        // Brief realistic sandbox gateway authorization pause
        await new Promise((r) => setTimeout(r, 550));
        const isCard = paymentMethod === 'Stripe' || paymentMethod === 'Credit Card';
        if (isCard && getCardOutcome(demoCard.number) === 'Failed') {
          setGatewayError('Demo Gateway Declined: Test card 4000 0000 0000 0002 was declined by the sandbox issuer. Select an approved test card to complete checkout.');
          setBusy(false);
          return;
        }
      }

      const cardTag = payNow ? buildCardSummary(paymentMethod, demoCard) : null;
      const fullNotes = [orderNotes.trim(), cardTag ? `Paid via ${cardTag}` : '']
        .filter(Boolean)
        .join(' · ');

      const res = await apiFetch(`/api/workflows/services/${service.ServiceID}/order`, {
        method: 'POST',
        body: {
          orderNotes: fullNotes,
          payNow,
          paymentMethod,
        },
      });
      const o = res.order;
      notify(
        payNow
          ? `Service purchased via ${cardTag}! Contract #${o.AssignmentID} created & paid (${o.TransactionRef}).`
          : `Service booked! Contract #${o.AssignmentID} is now In Progress — pay anytime under Contracts & Payments.`,
        'success'
      );
      onSuccess?.(o);
    } catch (err) {
      notify(err.message, 'error');
    } finally {
      setBusy(false);
    }
  }

  return (
    <div className="modal-backdrop" onClick={onClose}>
      <div className="modal-card" style={{ maxWidth: 640 }} onClick={(e) => e.stopPropagation()}>
        <div className="modal-header">
          <div>
            <div className="flex-center gap-2" style={{ marginBottom: 6 }}>
              <span className="badge badge-accent">{service.CategoryName}</span>
              <span className="badge badge-neutral">{service.PricingModel} Package</span>
            </div>
            <h2 style={{ margin: 0, fontSize: '1.25rem', fontWeight: 700 }}>
              Purchase AI Service
            </h2>
            <p className="text-sm text-muted" style={{ margin: '4px 0 0' }}>
              Secure sandbox checkout backed by live SQL Server contracts &amp; fee calculation.
            </p>
          </div>
          <button className="btn btn-ghost btn-sm" onClick={onClose} aria-label="Close">
            <X size={18} />
          </button>
        </div>

        <form onSubmit={handleCheckout} className="modal-body">
          {/* Service Summary */}
          <div className="card mb-4" style={{ background: 'var(--bg-elevated)', padding: 16 }}>
            <div className="font-bold" style={{ fontSize: '1.04rem' }}>
              {service.ServiceTitle}
            </div>
            <div className="flex-center gap-2 text-xs text-muted mt-2">
              <span>Provided by <strong>{service.FreelancerName}</strong></span>
              {service.IsVerified && <BadgeCheck size={13} color="var(--emerald)" />}
              <span>·</span>
              <span className="flex-center" style={{ gap: 4 }}>
                <Clock size={12} /> {service.DeliveryDays} day turnaround
              </span>
            </div>
            <p className="text-xs text-secondary mt-2" style={{ marginBottom: 0 }}>
              {service.Description}
            </p>
          </div>

          {/* Transparent SQL Fee Breakdown */}
          <div className="dark-card mb-4" style={{ padding: 16 }}>
            <div className="flex-between mb-3" style={{ marginBottom: 8 }}>
              <span className="dark-pill">
                <ShieldCheck size={12} /> Transparent SQL Fee Engine
              </span>
              <span className="fee-live-label">LIVE FEE CALCULATION</span>
            </div>
            <div className="fee-row">
              <span>Service Package Price</span>
              <strong className="mono">{formatMoney(service.BasePrice)}</strong>
            </div>
            <div className="fee-row">
              <span>Included Platform Commission</span>
              <strong className="mono">{feePreview ? formatMoney(feePreview.PlatformFee) : '—'}</strong>
            </div>
            <div className="fee-row highlight">
              <span>Total Charged to {user?.DisplayName}</span>
              <strong className="mono">{formatMoney(service.BasePrice)}</strong>
            </div>
          </div>

          <div className="field mb-4">
            <label>Project Brief / Specific Requirements (optional)</label>
            <textarea
              className="textarea"
              placeholder="Share your dataset format, target environment, or acceptance goals for this AI service..."
              value={orderNotes}
              onChange={(e) => setOrderNotes(e.target.value)}
            />
          </div>

          {/* Payment Option + Demonstration Payment Gateway */}
          <div className="card mb-4" style={{ padding: 16 }}>
            <label
              style={{
                display: 'flex',
                alignItems: 'center',
                gap: 8,
                fontWeight: 600,
                fontSize: '0.88rem',
                cursor: 'pointer',
              }}
            >
              <input
                type="checkbox"
                checked={payNow}
                onChange={(e) => {
                  setPayNow(e.target.checked);
                  setGatewayError('');
                }}
              />
              Pay full amount upfront ({formatMoney(service.BasePrice)}) via Demo Payment Gateway
            </label>
            <div className="text-xs text-muted" style={{ marginLeft: 24, marginTop: 4 }}>
              Uncheck if you prefer to book the service now and pay in milestones later.
            </div>

            {payNow && (
              <div className="mt-4">
                <DemoPaymentGateway
                  paymentMethod={paymentMethod}
                  onChangeMethod={(m) => {
                    setPaymentMethod(m);
                    setGatewayError('');
                  }}
                  card={demoCard}
                  onChangeCard={(c) => {
                    setDemoCard(c);
                    setGatewayError('');
                  }}
                  allowPendingAndFailed={false}
                />
              </div>
            )}
          </div>

          {gatewayError && <div className="alert alert-error">{gatewayError}</div>}

          <div className="flex gap-2" style={{ justifyContent: 'flex-end' }}>
            <button type="button" className="btn btn-secondary" onClick={onClose} disabled={busy}>
              Cancel
            </button>
            <button type="submit" className="btn btn-emerald" disabled={busy}>
              {payNow ? <CreditCard size={15} /> : <ShoppingBag size={15} />}
              {busy
                ? 'Authorizing with Demo Gateway...'
                : payNow
                  ? `Authorize & Pay ${formatMoney(service.BasePrice)}`
                  : 'Book Service Now'}
            </button>
          </div>
        </form>
      </div>
    </div>
  );
}
