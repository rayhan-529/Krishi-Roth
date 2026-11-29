/**
 * "Delete my account" (Profile page). Google Play requires that users can
 * delete their account from inside the app and from the website.
 * Flow: check what blocks it -> send a 6-digit code -> enter the code -> deleted.
 */
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { useAuth } from '../context/AuthContext'
import { useLang } from '../context/LanguageContext'
import { useToast } from '../context/ToastContext'
import { get, post, setToken } from '../services/api'
import Icon from './Icon'
import { Alert, Card, Input, Modal, Spinner } from './ui'

export default function DeleteAccount() {
  const { lang, tr } = useLang()
  const toast = useToast()
  const navigate = useNavigate()
  const { setUser } = useAuth()
  const [open, setOpen] = useState(false)
  const [info, setInfo] = useState(null)
  const [busy, setBusy] = useState(false)
  const [sentTo, setSentTo] = useState(null)
  const [code, setCode] = useState('')
  const [error, setError] = useState('')

  async function start() {
    setOpen(true)
    setInfo(null)
    setSentTo(null)
    setCode('')
    setError('')
    try {
      const body = await get('/profile/delete')
      setInfo(body.data)
    } catch (err) {
      toast.error(err.message)
      setOpen(false)
    }
  }

  async function sendCode() {
    setBusy(true)
    setError('')
    try {
      const body = await post('/profile/delete/code')
      setSentTo(body.data.destination)
      toast.success(body.message)
    } catch (err) {
      setError(err.message)
    } finally {
      setBusy(false)
    }
  }

  async function confirm(event) {
    event.preventDefault()
    setBusy(true)
    setError('')
    try {
      const body = await post('/profile/delete', { code: code.trim() })
      toast.success(body.message)
      setToken(null)
      setUser(null)
      navigate('/', { replace: true })
    } catch (err) {
      setError(err.message)
      setBusy(false)
    }
  }

  return (
    <Card title={tr('অ্যাকাউন্ট মুছে ফেলুন', 'Delete account')}>
      <p className="small muted">
        {tr(
          'অ্যাকাউন্ট মুছলে আপনার নাম, মোবাইল, ইমেইল, ছবি, ঠিকানা, যাচাইয়ের ডকুমেন্ট, খাতা ও ফসলের হিসাব মুছে যাবে এবং আপনার বিজ্ঞাপন সরিয়ে নেওয়া হবে। আইন অনুযায়ী শেষ হওয়া লেনদেন ও ওয়ালেটের হিসাব নাম ছাড়া রাখা হয়। এটা ফেরানো যায় না।',
          'Deleting removes your name, mobile, email, photo, address, verification documents, notebooks and harvests, and takes down your listings. Finished trades and wallet records are kept without your name, as the law requires. This cannot be undone.',
        )}
      </p>
      <button type="button" className="btn btn-danger-outline" onClick={start}>
        <Icon name="trash" size={16} /> {tr('আমার অ্যাকাউন্ট মুছুন', 'Delete my account')}
      </button>

      <Modal open={open} title={tr('অ্যাকাউন্ট মুছে ফেলুন', 'Delete account')} onClose={() => !busy && setOpen(false)}>
        {!info ? <Spinner /> : !info.can_delete ? (
          <>
            <Alert tone="warning">{tr('এখনই অ্যাকাউন্ট মোছা যাবে না:', 'The account cannot be deleted yet:')}</Alert>
            <ul className="small">
              {info.blockers.map((b) => <li key={b.key}>{lang === 'en' ? b.en : b.bn}</li>)}
            </ul>
          </>
        ) : (
          <form onSubmit={confirm} className="form" noValidate>
            <Alert tone="warning">{tr('এটা ফেরানো যায় না। নিশ্চিত হলে যাচাই কোড নিন।', 'This cannot be undone. Get a confirmation code if you are sure.')}</Alert>
            {!sentTo ? (
              <button type="button" className="btn btn-outline" onClick={sendCode} disabled={busy || !info.code_destination}>
                {busy && <Spinner small />} {tr('যাচাই কোড পাঠান', 'Send confirmation code')}
                {info.code_destination && <> ({info.code_destination.destination})</>}
              </button>
            ) : (
              <>
                <p className="small">{tr('কোড পাঠানো হয়েছে:', 'Code sent to:')} <strong>{sentTo}</strong></p>
                <Input
                  label={tr('6 অঙ্কের কোড', '6-digit code')}
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  maxLength={6}
                  value={code}
                  onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))}
                />
              </>
            )}
            {!info.code_destination && <p className="small field-error">{tr('কোড পাঠাতে প্রোফাইলে ইমেইল দিন।', 'Add an email to your profile to receive the code.')}</p>}
            {error && <p className="small field-error">{error}</p>}
            <div className="form-actions">
              <button type="button" className="btn btn-ghost" onClick={() => setOpen(false)} disabled={busy}>{tr('বাতিল', 'Cancel')}</button>
              <button type="submit" className="btn btn-danger" disabled={busy || !sentTo || code.length !== 6}>
                {busy && sentTo && <Spinner small />} {tr('চিরতরে মুছুন', 'Delete forever')}
              </button>
            </div>
          </form>
        )}
      </Modal>
    </Card>
  )
}
