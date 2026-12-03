using System.Collections.Generic;
using Event_Bus;
using UnityEngine;

public class PhysicsManager : MonoBehaviour
{
    [field: SerializeField] private BoundsData boundsData;
    [SerializeField] private float restitution = 0.8f;
    [SerializeField] private List<TriggerZone> triggerZones = new();
    private const float BALL_RADIUS = 0.10f;

    private Bounds m_gameplayBounds;
    private readonly List<Ball> m_balls = new();

    private EventBinding<OnBallSpawnEvent> m_onBallSpawnBinding;
    private EventBinding<OnBallDespawnEvent> m_onBallDespawnBinding;

    private void Awake()
    {
        m_gameplayBounds = new Bounds(boundsData.center, boundsData.size);

        m_onBallSpawnBinding = new EventBinding<OnBallSpawnEvent>(e => m_balls.Add(e.ball));
        m_onBallDespawnBinding = new EventBinding<OnBallDespawnEvent>(e => m_balls.Remove(e.ball));

        EventBus<OnBallSpawnEvent>.Register(m_onBallSpawnBinding);
        EventBus<OnBallDespawnEvent>.Register(m_onBallDespawnBinding);
    }

    private void OnDestroy()
    {
        EventBus<OnBallSpawnEvent>.Unregister(m_onBallSpawnBinding);
        EventBus<OnBallDespawnEvent>.Unregister(m_onBallDespawnBinding);
        m_gameplayBounds.Dispose();
    }

    private void Update()
    {
        m_gameplayBounds.Update();
        ResolveBallCollisions();
    
        foreach (TriggerZone zone in triggerZones)
            zone.Update(m_balls, BALL_RADIUS);
    }

    private void ResolveBallCollisions()
    {
        float minDistance = BALL_RADIUS * 2f;

        for (int i = 0; i < m_balls.Count; i++)
        for (int j = i + 1; j < m_balls.Count; j++)
        {
            Ball a = m_balls[i];
            Ball b = m_balls[j];

            float distance = Vector3.Distance(a.transform.position,b.transform.position);

            if(distance > minDistance) continue;

            ResolveOverlap(a,b,distance,minDistance);

            Ball impactor = a.Velocity.sqrMagnitude > b.Velocity.sqrMagnitude ? a : b;
            Ball impacted = impactor == a ? b : a;

            Vector3 vn = (b.transform.position - a.transform.position).normalized;

            vn = a.Velocity.sqrMagnitude > b.Velocity.sqrMagnitude ? vn: -vn;

            vn = Vector3.Dot(impactor.Velocity,vn) * vn; 

            ApplyImpact(impactor,impacted,vn);
        }
    }

    private void ResolveOverlap(Ball a, Ball b, float distance, float minDistance)
    {
        float overlapDistance = minDistance - distance;

        Vector3 axis = (b.transform.position - a.transform.position).normalized;

        a.transform.position += (overlapDistance * 0.5f) * -axis;
        b.transform.position += (overlapDistance * 0.5f) * axis;        
    }

    private void ApplyImpact(Ball impactor, Ball impacted, Vector3 vn)
    {
        Vector3 vt = impactor.Velocity - vn;
        impactor.Velocity = vt;
        impacted.Velocity += vn * restitution;
    }
    
    
    private void OnDrawGizmos()
    {
        Gizmos.color = new Color(1f, 0f, 0f, 0.4f);
        Gizmos.DrawWireCube(boundsData.center, boundsData.size);

        foreach (TriggerZone zone in triggerZones)
            zone.DrawGizmos();
    }
}