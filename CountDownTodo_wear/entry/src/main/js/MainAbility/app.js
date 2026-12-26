import createLink from './common/link.js';

export default {
    link: null,
    onCreate() {
        if (typeof FeatureAbility !== 'undefined') {
            try {
                this.link = createLink(FeatureAbility);
            } catch (e) {
                console.warn('Wear Engine unavailable');
            }
        }
    },
    onDestroy() {
        if (this.link) this.link.stop();
    }
};
