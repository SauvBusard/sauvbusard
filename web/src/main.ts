import { mount } from 'svelte';
import App from './App.svelte';
import { installLogCapture } from './features/feedback/logbuffer';
import './styles/fonts.css';
import './styles/tokens.css';
import './styles/base.css';

installLogCapture();
mount(App, { target: document.getElementById('app')! });
