import { MotionConfig, motion, useReducedMotion } from 'motion/react';

const EASE_OUT_EXPO = [0.16, 1, 0.3, 1];

export function AppMotionProvider({ children }) {
    return (
        <MotionConfig reducedMotion="user" transition={{ duration: 0.16, ease: EASE_OUT_EXPO }}>
            {children}
        </MotionConfig>
    );
}

export function PageTransition({ routeKey, className = 'route-content', children }) {
    const reduce = useReducedMotion();
    return (
        <motion.div
            key={routeKey}
            className={className}
            initial={reduce ? false : { opacity: 0.85 }}
            animate={{ opacity: 1 }}
            transition={{ duration: 0.16, ease: EASE_OUT_EXPO }}
        >
            {children}
        </motion.div>
    );
}

// Animate the route once. All rows must be usable on the first frame.
export function StaggerContainer({ as: Element = 'div', ...props }) {
    return <Element {...props}/>;
}

export const StaggerItem = StaggerContainer;
