"""Generate Afterlight's original audio. No external recordings/samples are used."""
import numpy as np
import wave
from pathlib import Path

RATE = 24000
OUT = Path(__file__).resolve().parent
RNG = np.random.default_rng(89258)

def timeline(length): return np.arange(round(RATE * length)) / RATE

def noise(t,lo,hi):
    freqs = np.fft.rfftfreq(len(t),1/RATE)
    pool = RNG.normal(size=len(freqs)) + 1j*RNG.normal(size=len(freqs))
    scale = (1-np.exp(-(freqs/max(lo,1))**4)) * np.exp(-(freqs/hi)**3)
    signal = np.fft.irfft(pool*scale,n=len(t))
    return signal / max(.0001, np.std(signal))

def harmonic(t,f,weights):
    return sum(w*np.sin(2*np.pi*f*i*t+.31*i*i) for i,w in enumerate(weights,1))

def save(name,a,peak=.76):
    a=np.tanh(a*1.15)
    a=(a/max(.001,np.max(np.abs(a)))*peak*32767).astype('<i2')
    with wave.open(str(OUT/(name+'.wav')),'wb') as f:
        f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(a.tobytes())

t=timeline(3.0)
beat=.88+.10*np.sin(2*np.pi*2*t)+.06*np.sin(2*np.pi*5*t)
save('EngineLow', harmonic(t,48,[.60,.36,.21,.13,.15,.06,.05,.04,.021,.02])*beat + noise(t,76,2400)*.095)
save('EngineHigh', harmonic(t,107,[.41,.55,.32,.24,.11,.08,.07,.04,.04,.02])*beat + noise(t,120,4300)*.12)
save('Traffic', harmonic(t,57,[.64,.29,.15,.10,.05,.025,.012])*beat + noise(t,57,2000)*.062)
save('Wind', .39*noise(t,35,480)+.11*noise(t,480,3600), .60)
save('Tyre', .31*noise(t,460,4400)+.139*noise(t,150,550)+.089*harmonic(t,360,[1,.18,.10]),.60)
t=timeline(.48)
shape=(1-np.exp(-t*310))*np.exp(-t*12)
save('Bump',(.84*noise(t,42,400)+.18*noise(t,320,4200)+.4*np.sin(2*np.pi*61*t))*shape)
t=timeline(.45)
shape=(1-np.exp(-180*t))*np.exp(-8.5*t)
save('Gate',shape*(.45*np.sin(2*np.pi*510*t)+.38*np.sin(2*np.pi*765*t)*np.clip((t-.072)*13,0,1)+.09*np.sin(2*np.pi*1020*t)),.60)
